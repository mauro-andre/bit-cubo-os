#!/usr/bin/env bash
# Abre a VM local no KRDC (Flatpak): sobe a VM se estiver desligada e conecta no VNC.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if ! podman ps --format '{{.Names}}' | grep -qx 'bit-cubo-vm'; then
  scripts/vm-up.sh
fi

exec flatpak run org.kde.krdc --fullscreen "vnc://127.0.0.1:${VM_VNC_PORT:-5900}"
