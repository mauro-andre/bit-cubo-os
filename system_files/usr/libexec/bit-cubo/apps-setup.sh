#!/bin/bash
# Bit Cubo OS — first-boot idempotente: Flatpaks da casa (instalação --user).
# Roda como serviço de USUÁRIO na sessão (graphical-session-pre): o flatpak
# precisa do session bus, que não existe no boot system-wide.
# Só instala o que falta; nunca remove nem sobrescreve flatpaks do usuário.
# Sai 1 se algo ficou faltando → marker não é criado → retry na próxima sessão.
set -euo pipefail

state="${XDG_STATE_HOME:-$HOME/.local/state}"
mkdir -p "$state"

# Remote OCI do Bucket Drive (index no GitHub Pages do repo)
flatpak remote-add --user --if-not-exists --no-gpg-verify bucket-drive \
  oci+https://mauro-andre.github.io/bucket-drive
# Flathub por usuário (--user não enxerga remotes system-wide)
flatpak remote-add --user --if-not-exists flathub \
  https://dl.flathub.org/repo/flathub.flatpakrepo

# Satty não está no Flathub: bundle oficial pinado do GitHub release
SATTY_VERSION="v0.23.0"
SATTY_URL="https://github.com/Satty-org/Satty/releases/download/${SATTY_VERSION}/satty-${SATTY_VERSION}.flatpak"

install_if_missing() {
  local app="$1" remote="$2"
  if ! flatpak list --app --columns=application | grep -qx "$app"; then
    flatpak install --user -y "$remote" "$app" || true
  fi
}

install_if_missing io.github.kolunmi.Bazaar flathub
install_if_missing io.missioncenter.MissionCenter flathub
install_if_missing org.onlyoffice.desktopeditors flathub
install_if_missing io.github.mauro_andre.bucket-drive bucket-drive
install_if_missing dev.zed.Zed flathub

if ! flatpak list --app --columns=application | grep -qx org.satty.Satty; then
  curl -sL -o "$state/satty.flatpak" "$SATTY_URL" \
    && flatpak install --user -y "$state/satty.flatpak" || true
  rm -f "$state/satty.flatpak"
fi

# Retry na próxima sessão se algo faltou (rede fora, remote OCI fora do ar…)
for app in \
  io.github.kolunmi.Bazaar \
  io.missioncenter.MissionCenter \
  org.onlyoffice.desktopeditors \
  io.github.mauro_andre.bucket-drive \
  dev.zed.Zed \
  org.satty.Satty; do
  flatpak list --app --columns=application | grep -qx "$app" || exit 1
done