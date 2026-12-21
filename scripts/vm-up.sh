#!/usr/bin/env bash
# Sobe a VM local do Bit Cubo OS (QEMU em container rootless, com KVM).
# Console gráfico via VNC em 127.0.0.1:5900 (KRDC/qualquer cliente VNC),
# SSH em 127.0.0.1:2222 (scripts/vm-ssh.sh). Sem libvirt/sudo no host.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DISK="$ROOT/output/qcow2/disk.qcow2"
if [[ ! -f "$DISK" ]]; then
  echo "erro: $DISK não existe. Gere o qcow2 local (scripts/build-vm-image.sh) ou baixe o artifact." >&2
  exit 1
fi

KEY="${VM_KEY:-$HOME/.config/bit-cubo-os/vm_key}"
if [[ ! -f "$KEY" ]]; then
  echo "erro: chave SSH da VM não encontrada em $KEY." >&2
  echo "       A chave pública correspondente está em disk_config/disk.toml." >&2
  exit 1
fi

# Imagem local de ferramentas de VM (cria se não existir).
if ! podman image exists localhost/bit-cubo-vm-tools; then
  podman build -t localhost/bit-cubo-vm-tools -f scripts/vm/Containerfile scripts/vm
fi

mkdir -p output/vm output/shots
# Limpa socket antigo de execuções anteriores.
rm -f output/vm/qmp.sock output/vm/screen.ppm
if podman container exists bit-cubo-vm; then
  podman rm -f bit-cubo-vm >/dev/null 2>&1 || true
fi

# Portas: 2222 (SSH via hostfwd do QEMU user-net) e 5900 (VNC).
VNC_PORT="${VM_VNC_PORT:-5900}"
SSH_PORT="${SSH_PORT:-2222}"

# 3D acelerado (virgl) via render node do host; EGL headless + VNC + QMP.
DRI_DEV="${VM_DRI_DEV:-/dev/dri/renderD128}"

podman run -d --name bit-cubo-vm \
  --device /dev/kvm \
  --device "$DRI_DEV" \
  --security-opt label=disable \
  -p "127.0.0.1:${SSH_PORT}:2222" \
  -p "127.0.0.1:${VNC_PORT}:5900" \
  -v "$ROOT/output/vm:/vm" \
  -v "$ROOT/output/qcow2:/disk" \
  localhost/bit-cubo-vm-tools \
  qemu-system-x86_64 \
    -name bit-cubo-os \
    -machine q35,accel=kvm \
    -cpu host -smp 4 -m 6144 \
    -rtc base=utc \
    -drive file=/disk/disk.qcow2,if=virtio,format=qcow2 \
    -device virtio-net-pci,netdev=n0 \
    -netdev user,id=n0,hostfwd=tcp:0.0.0.0:2222-:22 \
    -vga none \
    -device virtio-gpu-gl-pci \
    -device qemu-xhci -device usb-tablet \
    -display egl-headless \
    -vnc 0.0.0.0:0 \
    -serial file:/vm/serial.log \
    -qmp unix:/vm/qmp.sock,server=on,wait=off

echo "VM subindo (container bit-cubo-vm)."
echo "  VNC: vnc://127.0.0.1:${VNC_PORT}  (KRDC ou outro viewer)"
echo "  SSH: scripts/vm-ssh.sh"
echo "Aguardando SSH..."
for _ in $(seq 1 60); do
  if scripts/vm-ssh.sh true 2>/dev/null; then
    echo "SSH pronto. Screenshots: scripts/vm-shot.sh nome (output/shots/nome.png)"
    exit 0
  fi
  sleep 3
done
echo "SSH ainda não respondeu; use o VNC para acompanhar o boot ou scripts/vm-down.sh." >&2
exit 1
