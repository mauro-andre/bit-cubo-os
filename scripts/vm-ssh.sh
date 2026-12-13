#!/usr/bin/env bash
# SSH na VM de teste (libvirt: IP via lease DHCP; fallback qemu rootless legado).
set -euo pipefail
KEY="${VM_KEY:-/tmp/opencode/vm_key}"
if virsh domstate bit-cubo-os 2>/dev/null | grep -q running; then
  MAC=$(virsh domiflist bit-cubo-os | awk '$2 == "network" {print $5}' | head -1)
  IP=$(virsh net-dhcp-leases default 2>/dev/null | grep -i "$MAC" | awk '{print $5}' | cut -d/ -f1 | head -1)
  HOST="${IP:?sem lease DHCP ainda — aguarde o boot da VM}"
  PORT=22
else
  HOST=127.0.0.1
  PORT="${SSH_PORT:-2222}"
fi
exec ssh -i "$KEY" -p "$PORT" \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  -o ConnectTimeout=5 mauro@"$HOST" "$@"