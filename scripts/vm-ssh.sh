#!/usr/bin/env bash
# SSH na VM de teste (chave gerada em /tmp/opencode/vm_key, embutida no qcow2 via disk.toml).
set -euo pipefail
KEY="${VM_KEY:-/tmp/opencode/vm_key}"
PORT="${SSH_PORT:-2222}"
exec ssh -i "$KEY" -p "$PORT" \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  -o ConnectTimeout=5 mauro@127.0.0.1 "$@"