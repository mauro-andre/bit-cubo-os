#!/usr/bin/env bash
# Sincroniza o plugin PWA do repo pro dir de plugins de USUÁRIO do DMS na VM
# (~/.config/dms/plugins tem precedência sobre o baked em /etc/xdg/quickshell/dms-plugins).
# /usr é read-only em bootc — este é o caminho de iteração sem rebuild.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC="system_files/etc/xdg/quickshell/dms-plugins/bitcubo-pwa"
scripts/vm-ssh.sh 'mkdir -p ~/.config/dms/plugins/bitcubo-pwa'
for f in plugin.json PwaService.qml PwaLauncher.qml; do
  scripts/vm-ssh.sh "cat > ~/.config/dms/plugins/bitcubo-pwa/$f" < "$SRC/$f"
done
scripts/vm-ssh.sh 'export XDG_RUNTIME_DIR=/run/user/1000; systemctl --user restart dms.service'
echo "plugin PWA sincronizado + dms reiniciado na VM."
