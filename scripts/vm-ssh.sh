#!/usr/bin/env bash
# SSH na VM de teste (libvirt session: rede user/passt, forward 127.0.0.1:2222 → 22).
set -euo pipefail
KEY="${VM_KEY:-/tmp/opencode/vm_key}"
HOST=127.0.0.1
PORT="${SSH_PORT:-2222}"
exec ssh -i "$KEY" -p "$PORT" \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  -o ConnectTimeout=5 mauro@"$HOST" "$@"