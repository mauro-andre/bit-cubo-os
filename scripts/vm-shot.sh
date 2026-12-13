#!/usr/bin/env bash
# Screenshot da sessão Wayland dentro da VM → output/shots/ (pra crítica visual).
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p output/shots
NAME="${1:-shot-$(date +%Y%m%d-%H%M%S)}"
scripts/vm-ssh.sh 'export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0; grim /tmp/shot.png'
scp -i "${VM_KEY:-/tmp/opencode/vm_key}" -P "${SSH_PORT:-2222}" \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  mauro@127.0.0.1:/tmp/shot.png "output/shots/${NAME}.png"
echo "output/shots/${NAME}.png"