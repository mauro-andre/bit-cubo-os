#!/bin/bash
# Bit Cubo OS — build da imagem (chamado pelo Containerfile, padrão image-template)
set -ouex pipefail

### Repositórios
# Terra (Fyra Labs): empacotamento oficial de Umbriel/Luciole/noctalia-greeter no Fedora.
# Habilitado só durante o build; desabilitado na imagem final (updates vêm via bootc).
dnf5 -y install --nogpgcheck \
  --repofrompath 'terra,https://repos.fyralabs.com/terra$releasever' \
  --setopt='terra.gpgkey=https://repos.fyralabs.com/terra$releasever/key.asc' \
  terra-release terra-gpg-keys

### Pacotes
# Desktop Bit Cubo: Umbriel (compositor) + Noctalia (shell) + Luciole (files) + Greeter (login)
# Motor PWA: Chromium. Nativos: Flatpak. Terminal: kitty.
dnf5 install -y \
  umbriel xdg-desktop-portal-umbriel noctalia luciole noctalia-greeter \
  greetd chromium flatpak kitty \
  pipewire wireplumber pipewire-pulseaudio \
  bluez upower power-profiles-daemon brightnessctl \
  NetworkManager-wifi wpa_supplicant \
  mesa-dri-drivers mesa-vulkan-drivers mesa-libEGL mesa-libGLES libglvnd-egl \
  xdg-desktop-portal xdg-desktop-portal-gtk xdg-user-dirs \
  google-noto-sans-fonts google-noto-emoji-fonts google-noto-sans-cjk-ttc-fonts \
  google-noto-sans-arabic-fonts google-noto-sans-hebrew-fonts google-noto-sans-devanagari-fonts \
  google-noto-sans-bengali-fonts google-noto-sans-thai-fonts google-noto-sans-tamil-fonts \
  google-noto-sans-telugu-fonts google-noto-sans-kannada-fonts google-noto-sans-malayalam-fonts \
  google-noto-sans-gujarati-fonts google-noto-sans-gurmukhi-fonts google-noto-sans-oriya-fonts \
  google-noto-sans-sinhala-fonts google-noto-sans-myanmar-fonts google-noto-sans-khmer-fonts \
  google-noto-sans-lao-fonts google-noto-sans-georgian-fonts google-noto-sans-armenian-fonts \
  google-noto-sans-ethiopic-fonts jetbrains-mono-fonts \
  gnome-calculator fwupd \
  hicolor-icon-theme adwaita-icon-theme shared-mime-info desktop-file-utils \
  gnome-keyring gnome-keyring-pam libnotify wl-clipboard grim slurp \
  accountsservice git-core tmux \
  papirus-icon-theme plymouth plymouth-scripts plymouth-plugin-two-step abattis-cantarell-fonts \
  spice-vdagent qemu-guest-agent

# Terra fora da imagem final (override em /etc vence o vendor em /usr/share/dnf5/repos.d)
mkdir -p /etc/yum.repos.d
sed 's/^enabled=1/enabled=0/' /usr/share/dnf5/repos.d/terra.repo > /etc/yum.repos.d/terra.repo

### Arquivos do sistema (configs, plugin PWA, assets)
# Depois dos pacotes: nossas configs em /etc/xdg e /etc/greetd vencem as dos RPMs.
cp -avf "/ctx/system_files"/. /

### Sessão: Noctalia como serviço de usuário, iniciado pelo Umbriel
# Unit oficial do pacote, com WantedBy=umbriel-session.target habilitado.
# O symlink em umbriel-session.target.wants ativa pra TODOS os usuários
# (inclusive usuários existentes no rebase), sem tocar em ~/.config.
install -Dm644 /usr/share/noctalia/assets/noctalia.service /usr/lib/systemd/user/noctalia.service
sed -i 's/^# WantedBy=umbriel-session.target/WantedBy=umbriel-session.target/' \
  /usr/lib/systemd/user/noctalia.service
mkdir -p /usr/lib/systemd/user/umbriel-session.target.wants
ln -sf ../noctalia.service /usr/lib/systemd/user/umbriel-session.target.wants/noctalia.service

### Greeter (receita oficial: noctalia-greeter-print-greetd-config)
# /etc/greetd/config.toml vem do system_files (sessão Umbriel pinada).
useradd -r -s /usr/bin/nologin -d /var/lib/noctalia-greeter greetd 2>/dev/null || true
GREETER_USER=greetd noctalia-greeter-apply-appearance --setup-system || true
chown -R greetd:greetd /var/lib/noctalia-greeter
# State dir do greeter em /etc (persiste em rebase/update); config da marca baked.
chown -R greetd:greetd /etc/noctalia-greeter
systemctl enable greetd.service

### Flatpak: Flathub system-wide via /etc (persistente em bootc; /var não propaga no rebase)
mkdir -p /etc/flatpak/remotes.d
curl -sL https://flathub.org/repo/flathub.flatpakrepo -o /etc/flatpak/remotes.d/flathub.flatpakrepo

### uupd (ublue-os): motor de update bootc+flatpak+fwupd(notify), timer + polkit
curl -sL https://copr.fedorainfracloud.org/coprs/ublue-os/packages/repo/fedora-45/ublue-os-packages-fedora-45.repo \
  -o /etc/yum.repos.d/ublue-os-packages.repo
dnf5 install -y uupd
systemctl enable uupd.timer

### Serviços do sistema
systemctl enable NetworkManager.service
systemctl enable bluetooth.service
systemctl enable upower.service
systemctl enable power-profiles-daemon.service
systemctl enable accounts-daemon.service
systemctl enable qemu-guest-agent.service

# Oneshot de apps por usuário (flatpak --user precisa do session bus da sessão)
mkdir -p /usr/lib/systemd/user/graphical-session-pre.target.wants
ln -sf ../bit-cubo-apps.service \
  /usr/lib/systemd/user/graphical-session-pre.target.wants/bit-cubo-apps.service

### Identidade Bit Cubo (temas oficiais de bit-cubo-kde, convertidos pro stack)
# Pastas teal no Papirus (script vendored do bit-cubo-kde, MIT)
bash /ctx/papirus-folders -C teal -t Papirus-Dark -o -u
bash /ctx/papirus-folders -C teal -t Papirus-Light -o -u

# Splash de boot da marca (plymouth) + initramfs regenerado (padrão do template)
plymouth-set-default-theme bit-cubo
KERNEL_VERSION="$(rpm -q --queryformat='%{VERSION}-%{RELEASE}.%{ARCH}' kernel-core)"
DRACUT_NO_XATTR=1 dracut --no-hostonly --kver "$KERNEL_VERSION" --reproducible --add ostree \
  -f "/usr/lib/modules/$KERNEL_VERSION/initramfs.img"
chmod 0600 "/usr/lib/modules/$KERNEL_VERSION/initramfs.img"

# Seed por usuário (palettes/include/GTK) habilitado pra todos os usuários
mkdir -p /usr/lib/systemd/user/graphical-session-pre.target.wants
ln -sf ../bit-cubo-seed.service \
  /usr/lib/systemd/user/graphical-session-pre.target.wants/bit-cubo-seed.service