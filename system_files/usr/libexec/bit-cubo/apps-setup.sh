#!/bin/bash
# Bit Cubo OS — first-boot idempotente: Flatpaks da casa.
# Bazaar (store), Mission Center (monitor), OnlyOffice (suite office),
# Bucket Drive (sync S3 do mauro, remote OCI próprio no GHCR).
# Só instala o que falta; nunca remove nem sobrescreve flatpaks do usuário.
# Funciona em install limpo E em rebase (onde /var/lib/flatpak persiste).
set -euo pipefail

# Remote OCI do Bucket Drive (index no GitHub Pages do repo)
flatpak remote-add --system --if-not-exists --no-gpg-verify bucket-drive \
  oci+https://mauro-andre.github.io/bucket-drive

for app in \
  io.github.kolunmi.Bazaar \
  io.missioncenter.MissionCenter \
  org.onlyoffice.DesktopEditors \
  io.github.mauro_andre.bucket-drive \
  dev.zed.Zed \
  com.gabm.satty; do
  if ! flatpak list --system --app --columns=application | grep -qx "$app"; then
    remote=flathub
    [ "$app" = "io.github.mauro_andre.bucket-drive" ] && remote=bucket-drive
    flatpak install --system -y "$remote" "$app" || true
  fi
done