#!/bin/bash
# Bit Cubo OS — build da imagem (chamado pelo Containerfile, padrão image-template)
set -ouex pipefail

### Repositórios (Dux Labs + niri)
# COPRs habilitados só durante o build; desligados na imagem final (updates vêm via bootc).
#   duxlabs/dux-repo: dux-qt-runtime, suíte Dux (greeter/search/calendar/files/edit/gop/icons),
#                     matugen, material-symbols-fonts
#   duxlabs/dms:      dms (Dux Modular Shell) + dms-cli
#   yalter/niri:      niri (compositor, mantenedor upstream) + xwayland-satellite
FEDORA_VER="$(rpm -E %fedora)"
for repo in "duxlabs/dux-repo" "duxlabs/dms" "yalter/niri"; do
  owner="${repo%/*}"
  name="${repo#*/}"
  curl -fsSL --retry 5 --retry-all-errors --retry-delay 2 \
    "https://copr.fedorainfracloud.org/coprs/${owner}/${name}/repo/fedora-${FEDORA_VER}/${owner}-${name}-fedora-${FEDORA_VER}.repo" \
    -o "/etc/yum.repos.d/copr-${owner}-${name}.repo"
done

### Pacotes
# Desktop Bit Cubo: niri (compositor Wayland) + suíte Dux completa
# (DMS shell, greeter, search, calendar, files, edit, gop, icons) + Chromium (motor PWA).
# Nativos: Flatpak. Terminal: kitty.
dnf5 install -y \
  niri dms dux-greeter dux-search dux-calendar dux-files dux-edit dux-gop dux-icons \
  matugen material-symbols-fonts qt6-qtmultimedia \
  greetd chromium flatpak kitty jq acl wtype cava \
  pipewire wireplumber pipewire-pulseaudio \
  bluez upower power-profiles-daemon brightnessctl \
  NetworkManager-wifi wpa_supplicant \
  mesa-dri-drivers mesa-vulkan-drivers mesa-libEGL mesa-libGLES libglvnd-egl \
  xdg-desktop-portal xdg-desktop-portal-gtk xdg-desktop-portal-gnome xdg-user-dirs \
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
  bash-completion fzf zoxide eza bat ripgrep fd-find fastfetch btop just \
  firewalld libva-intel-media-driver libva-utils \
  papirus-icon-theme adw-gtk3-theme plymouth plymouth-scripts plymouth-plugin-two-step abattis-cantarell-fonts \
  spice-vdagent qemu-guest-agent

### VSCodium (editor da casa, nativo — não Flatpak)
# Repo oficial habilitado só durante o build; desligado na imagem final (updates via bootc).
curl -fsSL --retry 5 --retry-all-errors --retry-delay 2 \
  https://repo.vscodium.dev/vscodium.gpg -o /etc/pki/rpm-gpg/RPM-GPG-KEY-vscodium
rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-vscodium
cat > /etc/yum.repos.d/vscodium.repo <<'EOF'
[vscodium]
name=VSCodium Repo
baseurl=https://repo.vscodium.dev/rpm
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-vscodium
metadata_expire=1h
EOF
dnf5 install -y codium

### RPM Fusion (free + nonfree): codecs completos (FFmpeg/GStreamer) baked no build.
# Repos/servidores ficam desligados no final (updates vêm via bootc, como os COPRs).
# Usa download1 direto (metalink/mirrors dão DNS instável em container).
curl -fsSL --retry 5 --retry-all-errors --retry-delay 2 \
  "https://download1.rpmfusion.org/free/fedora/rpmfusion-free-release-${FEDORA_VER}.noarch.rpm" \
  -o /tmp/rpmfusion-free-release.rpm
curl -fsSL --retry 5 --retry-all-errors --retry-delay 2 \
  "https://download1.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${FEDORA_VER}.noarch.rpm" \
  -o /tmp/rpmfusion-nonfree-release.rpm
dnf5 install -y /tmp/rpmfusion-free-release.rpm /tmp/rpmfusion-nonfree-release.rpm
rm -f /tmp/rpmfusion-free-release.rpm /tmp/rpmfusion-nonfree-release.rpm
for repo_file in /usr/share/dnf5/repos.d/rpmfusion-*.repo /etc/yum.repos.d/rpmfusion-*.repo; do
  [ -e "$repo_file" ] || continue
  sed -i -E \
    -e 's|^#?baseurl=http://download1.rpmfusion.org|baseurl=https://download1.rpmfusion.org|' \
    -e 's|^metalink=.*|#metalink=|' \
    "$repo_file"
done
dnf5 install -y --allowerasing \
  ffmpeg ffmpeg-libs \
  gstreamer1-plugins-good gstreamer1-plugins-bad-free \
  gstreamer1-plugins-ugly gstreamer1-plugins-bad-freeworld \
  gstreamer1-plugin-openh264

### Starship (prompt) — binário oficial pinado (não há RPM no Fedora 45)
STARSHIP_VERSION="1.28.1"
STARSHIP_SHA256="e37c84a07c3ed34da273934c2474380ddac1f1c67a6593051e8a938b04e3e168"
curl -fsSL --retry 5 --retry-all-errors --retry-delay 2 \
  "https://github.com/starship/starship/releases/download/v${STARSHIP_VERSION}/starship-x86_64-unknown-linux-musl.tar.gz" \
  -o /tmp/starship.tar.gz
echo "${STARSHIP_SHA256}  /tmp/starship.tar.gz" | sha256sum -c -
tar -xzf /tmp/starship.tar.gz -C /tmp starship
install -Dm0755 /tmp/starship /usr/bin/starship
rm -f /tmp/starship.tar.gz /tmp/starship
starship --version

# COPRs, VSCodium e RPM Fusion fora da imagem final (updates vêm via bootc; rebuild usa os repos de novo)
for repo_file in /etc/yum.repos.d/copr-*.repo; do
  sed -i 's/^enabled=1/enabled=0/' "$repo_file"
done
[ -e /etc/yum.repos.d/vscodium.repo ] && sed -i 's/^enabled=1/enabled=0/' /etc/yum.repos.d/vscodium.repo
for repo_file in /usr/share/dnf5/repos.d/rpmfusion-*.repo /etc/yum.repos.d/rpmfusion-*.repo; do
  [ -e "$repo_file" ] || continue
  sed -i 's/^enabled=1/enabled=0/' "$repo_file"
done

### Arquivos do sistema (configs, plugins DMS, assets)
# Depois dos pacotes: nossas configs em /etc/xdg e /etc/greetd vencem as dos RPMs.
cp -avf "/ctx/system_files"/. /

### Sessão: niri como compositor + DMS como serviço de usuário
# Equivale a `systemctl --user add-wants niri.service dms`: vale pra TODOS os usuários
# (inclusive usuários existentes no rebase), sem tocar em ~/.config.
mkdir -p /usr/lib/systemd/user/niri.service.wants
ln -sf ../dms.service /usr/lib/systemd/user/niri.service.wants/dms.service

# Serviços da suíte Dux habilitados pra todos os usuários:
#   dsearch  -> default.target (busca indexada pro launcher)
#   dcal     -> graphical-session.target (calendário em background)
#   dfiles   -> graphical-session.target (FileManager1 + portal file chooser)
mkdir -p /usr/lib/systemd/user/default.target.wants
ln -sf ../dsearch.service /usr/lib/systemd/user/default.target.wants/dsearch.service
mkdir -p /usr/lib/systemd/user/graphical-session.target.wants
ln -sf ../dcal.service /usr/lib/systemd/user/graphical-session.target.wants/dcal.service
ln -sf ../dfiles.service /usr/lib/systemd/user/graphical-session.target.wants/dfiles.service

### Greeter: Dux Greeter (greetd + niri)
# /etc/greetd/config.toml e niri.kdl vêm do system_files.
systemctl enable greetd.service
# Seed da marca pro cache do greeter em /var/cache/dms-greeter (não propaga em rebase).
systemctl enable bit-cubo-greeter-seed.service

### Flatpak: Flathub system-wide via /etc (persistente em bootc; /var não propaga no rebase)
mkdir -p /etc/flatpak/remotes.d
curl -fsSL --retry 5 --retry-all-errors --retry-delay 2 \
  https://flathub.org/repo/flathub.flatpakrepo -o /etc/flatpak/remotes.d/flathub.flatpakrepo

### uupd (ublue-os): motor de update bootc+flatpak+fwupd(notify), timer + polkit
curl -fsSL --retry 5 --retry-all-errors --retry-delay 2 \
  https://copr.fedorainfracloud.org/coprs/ublue-os/packages/repo/fedora-45/ublue-os-packages-fedora-45.repo \
  -o /etc/yum.repos.d/ublue-os-packages.repo
dnf5 install -y uupd
sed -i 's/^enabled=1/enabled=0/' /etc/yum.repos.d/ublue-os-packages.repo
systemctl enable uupd.timer

### Serviços do sistema
systemctl enable NetworkManager.service
systemctl enable firewalld.service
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

# Seed por usuário (configs DMS/niri/plugins/GTK) habilitado pra todos os usuários
mkdir -p /usr/lib/systemd/user/graphical-session-pre.target.wants
ln -sf ../bit-cubo-seed.service \
  /usr/lib/systemd/user/graphical-session-pre.target.wants/bit-cubo-seed.service
