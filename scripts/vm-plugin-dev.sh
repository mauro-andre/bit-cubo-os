#!/usr/bin/env bash
# Sincroniza o plugin do repo pro local dev dir do Noctalia NA VM
# (~/.local/share/noctalia/plugins tem precedência sobre o baked em /usr/share).
# /usr é read-only em bootc — este é o caminho de iteração sem rebuild.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/vm-ssh.sh 'mkdir -p ~/.local/share/noctalia/plugins/pwa'
for f in plugin.toml service.luau launcher.luau taskbar.luau; do
  scripts/vm-ssh.sh "cat > ~/.local/share/noctalia/plugins/pwa/$f" \
    < "system_files/usr/share/bit-cubo/plugins/pwa/$f"
done
scripts/vm-ssh.sh 'export XDG_RUNTIME_DIR=/run/user/1000; systemctl --user restart noctalia.service'
echo "plugin sincronizado + noctalia reiniciado na VM."