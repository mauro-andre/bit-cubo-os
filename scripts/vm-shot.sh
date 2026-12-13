#!/usr/bin/env bash
# Screenshot do console gráfico da VM (virsh screenshot) → output/shots/.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p output/shots
NAME="${1:-shot-$(date +%Y%m%d-%H%M%S)}"
virsh screenshot bit-cubo-os /tmp/opencode/vm-shot.ppm >/dev/null
magick /tmp/opencode/vm-shot.ppm "output/shots/${NAME}.png"
echo "output/shots/${NAME}.png"