#!/usr/bin/env bash
# Sobe a VM de teste no libvirt (console gráfico no virt-manager).
# Uso: scripts/vm-up.sh
set -euo pipefail
cd "$(dirname "$0")/.."
DISK="$PWD/output/qcow2/disk.qcow2"
if [[ ! -f "$DISK" ]]; then
  echo "erro: $DISK não existe." >&2
  echo "Baixe o artifact disk-qcow2 do workflow build-disk.yml (Actions) pra output/." >&2
  exit 1
fi
# (Re)define sempre: mantém o domínio em sincronia com o XML do repo.
sed "s|__DISK__|${DISK}|" scripts/bit-cubo-os.xml > /tmp/opencode/bit-cubo-os.xml
virsh define /tmp/opencode/bit-cubo-os.xml >/dev/null
if [[ "$(virsh domstate bit-cubo-os)" != "running" ]]; then
  virsh start bit-cubo-os
fi
echo "VM rodando. Console gráfico: virt-manager → bit-cubo-os (login mauro / bitcubo)."
echo "Aguardando SSH..."
for _ in $(seq 1 40); do
  if scripts/vm-ssh.sh true 2>/dev/null; then
    echo "SSH pronto: scripts/vm-ssh.sh"
    exit 0
  fi
  sleep 3
done
echo "SSH ainda não respondeu; veja o console no virt-manager." >&2