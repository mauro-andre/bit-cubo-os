#!/usr/bin/env bash
# Sobe a VM de teste do Bit Cubo OS (rootless, KVM). Sem sudo.
# Uso: scripts/run-vm.sh [caminho-do-qcow2]
set -euo pipefail
cd "$(dirname "$0")/.."

DISK="${1:-output/qcow2/disk.qcow2}"
SSH_PORT="${SSH_PORT:-2222}"
RAM="${RAM:-6G}"
CPUS="${CPUS:-4}"

if [[ ! -f "$DISK" ]]; then
  echo "erro: $DISK não existe. Gere com o workflow build-disk.yml (artifact) ou 'just build-qcow2'." >&2
  exit 1
fi
if [[ ! -r /dev/kvm || ! -w /dev/kvm ]]; then
  echo "erro: /dev/kvm sem acesso pro usuário." >&2
  exit 1
fi

mkdir -p output/shots
if [[ -f output/vm.pid ]] && kill -0 "$(cat output/vm.pid)" 2>/dev/null; then
  echo "VM já rodando (pid $(cat output/vm.pid))." >&2
  exit 1
fi

qemu-system-x86_64 \
  -enable-kvm -cpu host -smp "$CPUS" -m "$RAM" \
  -machine q35 \
  -drive "file=${DISK},if=virtio,format=qcow2" \
  -device virtio-gpu-pci,xres=1920,yres=1080 \
  -display none \
  -netdev "user,id=n0,hostfwd=tcp:127.0.0.1:${SSH_PORT}-:22" \
  -device virtio-net-pci,netdev=n0 \
  -device qemu-xhci -device usb-tablet \
  -serial file:output/vm-serial.log \
  -qmp unix:output/vm-qmp.sock,server=on,wait=off \
  -pidfile output/vm.pid \
  -daemonize

echo "VM bootando. SSH: scripts/vm-ssh.sh  (porta ${SSH_PORT})"
echo "Serial: output/vm-serial.log | Screenshots: scripts/vm-shot.sh"