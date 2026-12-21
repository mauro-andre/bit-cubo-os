#!/usr/bin/env bash
# Screenshot do console gráfico da VM (framebuffer do VNC do QEMU) → output/shots/<nome>.png.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
mkdir -p output/shots output/vm
NAME="${1:-shot-$(date +%Y%m%d-%H%M%S)}"
python3 scripts/vm/vncsnap.py 127.0.0.1 "${VM_VNC_PORT:-5900}" output/vm/screen.ppm
magick output/vm/screen.ppm "output/shots/${NAME}.png"
echo "output/shots/${NAME}.png"
