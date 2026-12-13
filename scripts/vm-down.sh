#!/usr/bin/env bash
# Desliga a VM de teste (shutdown gracioso; destroy só se travar).
set -euo pipefail
if [[ "$(virsh domstate bit-cubo-os 2>/dev/null)" != "running" ]]; then
  echo "VM já está desligada."
  exit 0
fi
virsh shutdown bit-cubo-os
for _ in $(seq 1 10); do
  [[ "$(virsh domstate bit-cubo-os)" != "running" ]] && { echo "VM desligada."; exit 0; }
  sleep 2
done
virsh destroy bit-cubo-os
echo "VM forçada a desligar (destroy)."