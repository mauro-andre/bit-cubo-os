#!/usr/bin/env bash
# Sincroniza o plugin do repo pra o local dev dir do Noctalia NA VM
# (~/.local/share/noctalia/plugins tem precedência sobre o baked em /usr/share).
# /usr é read-only em bootc — este é o caminho de iteração sem rebuild.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/vm-ssh.sh 'mkdir -p ~/.local/share/noctalia/plugins/pwa'
scp -i "${VM_KEY:-/tmp/opencode/vm_key}" -P "${SSH_PORT:-2222}" \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  system_files/usr/share/bit-cubo/plugins/pwa/* \
  mauro@127.0.0.1:.local/share/noctalia/plugins/pwa/
scripts/vm-ssh.sh 'export XDG_RUNTIME_DIR=/run/user/1000; systemctl --user restart noctalia.service'
echo "plugin sincronizado + noctalia reiniciado na VM."