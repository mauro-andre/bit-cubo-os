#!/bin/bash
# Bit Cubo OS — build da imagem (chamado pelo Containerfile, padrão image-template)
set -ouex pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Lista única de pacotes gerenciados (também usada pelo preflight do workflow)
source "${SCRIPT_DIR}/packages.sh"
# Setup dos repositórios externos (também usado pelo preflight do workflow)
source "${SCRIPT_DIR}/repos.sh"

### Repositórios (Dux Labs + niri)
# COPRs habilitados só durante o build; desligados na imagem final (updates vêm via bootc).
#   duxlabs/dux-repo: dux-qt-runtime, suíte Dux (greeter/search/calendar/files/edit/gop/icons),
#                     matugen, material-symbols-fonts
#   duxlabs/dms:      dms (Dux Modular Shell) + dms-cli
#   yalter/niri:      niri (compositor, mantenedor upstream) + xwayland-satellite
setup_copr_repos

### Pacotes
# Desktop Bit Cubo: niri (compositor Wayland) + suíte Dux completa
# (DMS shell, greeter, search, calendar, files, edit, gop, icons) + Chromium (motor PWA).
# Nativos: Flatpak. Terminal: kitty.
dnf5 install -y "${BITCUBO_PKGS_MAIN[@]}"

### VSCodium (editor da casa, nativo — não Flatpak)
# Repo oficial habilitado só durante o build; desligado na imagem final (updates via bootc).
setup_vscodium_repo
dnf5 install -y "${BITCUBO_PKGS_CODIUM[@]}"

### RPM Fusion (free + nonfree): codecs completos (FFmpeg/GStreamer) baked no build.
# Repos/servidores ficam desligados no final (updates vêm via bootc, como os COPRs).
setup_rpmfusion_repos
dnf5 install -y --allowerasing "${BITCUBO_PKGS_CODECS[@]}"

### Starship (prompt) — binário oficial pinado (não há RPM no Fedora 45)
STARSHIP_VERSION="1.28.1"
STARSHIP_SHA256="e37c84a07c3ed34da273934c2474380ddac1f1c67a6593051e8a938b04e3e168"
curl -4 -fsSL --connect-timeout 15 --max-time 300 --retry 5 --retry-all-errors --retry-delay 2 \
  "https://github.com/starship/starship/releases/download/v${STARSHIP_VERSION}/starship-x86_64-unknown-linux-musl.tar.gz" \
  -o /tmp/starship.tar.gz
echo "${STARSHIP_SHA256}  /tmp/starship.tar.gz" | sha256sum -c -
tar -xzf /tmp/starship.tar.gz -C /tmp starship
install -Dm0755 /tmp/starship /usr/bin/starship
rm -f /tmp/starship.tar.gz /tmp/starship
starship --version

# COPRs, VSCodium e RPM Fusion fora da imagem final (updates vêm via bootc; rebuild usa os repos de novo)
disable_external_repos

### Arquivos do sistema (configs, plugins DMS, assets)
# Depois dos pacotes: nossas configs em /etc/xdg e /etc/greetd vencem as dos RPMs.
cp -avf "/ctx/system_files"/. /
# dux-files instala o service do FileManager1 com nome fora do padrão D-Bus; o nosso
# system_files traz org.freedesktop.FileManager1.service correto.
rm -f /usr/share/dbus-1/services/dev.duxlabs.files.FileManager1.service

# Bit Cubo Web: sandbox helper do CEF precisa ser setuid root na imagem final.
if [ -f /usr/libexec/bitcubo-web/chrome-sandbox ]; then
  chown root:root /usr/libexec/bitcubo-web/chrome-sandbox
  chmod 4755 /usr/libexec/bitcubo-web/chrome-sandbox
fi

### Sessão: niri como compositor + Bit Cubo Shell como serviço de usuário
# Equivale a `systemctl --user add-wants niri.service bitcubo-shell`: vale pra TODOS
# os usuários (inclusive existentes no rebase), sem tocar em ~/.config.
# O DMS continua instalado como rollback (`bitcubo-shell session-mode dms`), mas
# não é mais iniciado por padrão.
mkdir -p /usr/lib/systemd/user/niri.service.wants
rm -f /usr/lib/systemd/user/niri.service.wants/dms.service
ln -sf ../bitcubo-shell.service /usr/lib/systemd/user/niri.service.wants/bitcubo-shell.service

# Serviços da suíte Dux habilitados pra todos os usuários:
#   dsearch  -> default.target (busca indexada pro launcher)
#   dcal     -> graphical-session.target (calendário em background)
#   dfiles   -> graphical-session.target (FileManager1 + portal file chooser)
mkdir -p /usr/lib/systemd/user/default.target.wants
ln -sf ../dsearch.service /usr/lib/systemd/user/default.target.wants/dsearch.service
mkdir -p /usr/lib/systemd/user/graphical-session.target.wants
ln -sf ../dcal.service /usr/lib/systemd/user/graphical-session.target.wants/dcal.service
ln -sf ../dfiles.service /usr/lib/systemd/user/graphical-session.target.wants/dfiles.service
ln -sf ../bitcubo-clipboard.service /usr/lib/systemd/user/graphical-session.target.wants/bitcubo-clipboard.service

### Greeter: Dux Greeter (greetd + niri)
# /etc/greetd/config.toml e niri.kdl vêm do system_files.
systemctl enable greetd.service
# Seed da marca pro cache do greeter em /var/cache/dms-greeter (não propaga em rebase).
systemctl enable bit-cubo-greeter-seed.service

### Flatpak: Flathub system-wide via /etc (persistente em bootc; /var não propaga no rebase)
mkdir -p /etc/flatpak/remotes.d
curl -4 -fsSL --connect-timeout 15 --max-time 60 --retry 5 --retry-all-errors --retry-delay 2 \
  https://flathub.org/repo/flathub.flatpakrepo -o /etc/flatpak/remotes.d/flathub.flatpakrepo

### uupd (ublue-os): motor de update bootc+flatpak+fwupd(notify), timer + polkit
setup_uupd_repo
dnf5 install -y "${BITCUBO_PKGS_UPDATE[@]}"
disable_external_repos
# Atualizações somente manuais (plugin bitcuboSystem / pkexec uupd): sem timers automáticos.
systemctl disable bootc-fetch-apply-updates.timer uupd.timer 2>/dev/null || true
systemctl mask bootc-fetch-apply-updates.timer bootc-fetch-apply-updates.service   uupd.timer uupd.service

### Manifesto do build (o preflight do workflow compara com os repos para decidir se rebuilda)
MANIFEST_PATH="/usr/share/bit-cubo/build-manifest.json"
mkdir -p "$(dirname "${MANIFEST_PATH}")"
ALL_PKGS=("${BITCUBO_PKGS_MAIN[@]}" "${BITCUBO_PKGS_CODIUM[@]}" "${BITCUBO_PKGS_CODECS[@]}" "${BITCUBO_PKGS_UPDATE[@]}")
rpm -q --qf '%{NAME}\t%{EVR}.%{ARCH}\n' "${ALL_PKGS[@]}" | sort -u | \
  jq -Rn \
    --arg base_image "quay.io/fedora/fedora-bootc:45" \
    --arg base_digest "${BASE_IMAGE_DIGEST:-unknown}" \
    --arg starship_version "${STARSHIP_VERSION}" \
    --arg starship_sha256 "${STARSHIP_SHA256}" \
    '{base_image: $base_image, base_digest: $base_digest, starship: {version: $starship_version, sha256: $starship_sha256}, packages: (reduce inputs as $line ({}; ($line | split("\t")) as $p | .[$p[0]] = $p[1]))}' \
    > "${MANIFEST_PATH}"

### Serviços do sistema
systemctl enable NetworkManager.service
systemctl enable firewalld.service
systemctl enable bluetooth.service
systemctl enable upower.service
systemctl enable power-profiles-daemon.service
systemctl enable accounts-daemon.service
systemctl enable qemu-guest-agent.service
# Locales en+pt para Flatpaks system (config fica em /var/lib/flatpak/repo/config;
# /var não propaga em rebase, então o oneshot root aplica no boot)
systemctl enable bit-cubo-flatpak-locale.service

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
