#!/usr/bin/env bash
# Sincroniza os plugins da casa pro dir de plugins de USUÁRIO do DMS na VM
# (~/.config/dms/plugins tem precedência sobre o baked em /etc/xdg/quickshell/dms-plugins).
# /usr é read-only em bootc — este é o caminho de iteração sem rebuild.
set -euo pipefail
cd "$(dirname "$0")/.."
for plugin in bitcubo-pwa bitcubo-tasks bitcubo-terminal bitcubo-windows; do
  src="system_files/etc/xdg/quickshell/dms-plugins/$plugin"
  scripts/vm-ssh.sh "mkdir -p ~/.config/dms/plugins/$plugin"
  for f in "$src"/*; do
    scripts/vm-ssh.sh "cat > ~/.config/dms/plugins/$plugin/$(basename "$f")" < "$f"
  done
done
scripts/vm-ssh.sh 'export XDG_RUNTIME_DIR=/run/user/1000; systemctl --user restart dms.service'
echo "plugins bitcubo-pwa, bitcubo-tasks, bitcubo-terminal e bitcubo-windows sincronizados + dms reiniciado na VM."
