#!/usr/bin/env bash
# SSH na VM local (QEMU user-net com forward 127.0.0.1:2222 → 22).
set -euo pipefail
KEY="${VM_KEY:-$HOME/.config/bit-cubo-os/vm_key}"
HOST=127.0.0.1
PORT="${SSH_PORT:-2222}"
exec ssh -i "$KEY" -p "$PORT" \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  -o LogLevel=ERROR -o ConnectTimeout=5 \
  mauro@"$HOST" "$@"
