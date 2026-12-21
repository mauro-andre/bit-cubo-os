#!/usr/bin/env bash
# Desliga a VM local (poweroff gracioso via SSH na VM; fallback QMP/remoção).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
if ! podman container exists bit-cubo-vm; then
  echo "VM já está desligada."
  exit 0
fi
# 1) poweroff gracioso dentro da VM (usuário de teste da VM: mauro/bitcubo)
scripts/vm-ssh.sh 'echo bitcubo | sudo -S poweroff' >/dev/null 2>&1 || true
for _ in $(seq 1 20); do
  if [[ "$(podman inspect -f '{{.State.Running}}' bit-cubo-vm 2>/dev/null || echo false)" != "true" ]]; then
    podman rm -f bit-cubo-vm >/dev/null 2>&1 || true
    echo "VM desligada."
    exit 0
  fi
  sleep 1
done
# 2) fallback: ACPI powerdown via QMP
if [[ -S output/vm/qmp.sock ]]; then
  python3 scripts/vm/qmp.py output/vm/qmp.sock powerdown >/dev/null 2>&1 || true
  for _ in $(seq 1 10); do
    if [[ "$(podman inspect -f '{{.State.Running}}' bit-cubo-vm 2>/dev/null || echo false)" != "true" ]]; then
      podman rm -f bit-cubo-vm >/dev/null 2>&1 || true
      echo "VM desligada."
      exit 0
    fi
    sleep 1
  done
fi
podman rm -f bit-cubo-vm >/dev/null 2>&1 || true
echo "VM forçada a desligar (container removido)."
