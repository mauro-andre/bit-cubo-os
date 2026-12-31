#!/usr/bin/env bash
# Abre a VM local no KRDC (Flatpak): sobe a VM se estiver desligada e conecta no VNC.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if ! podman ps --format '{{.Names}}' | grep -qx 'bit-cubo-vm'; then
  scripts/vm-up.sh
fi

# Aviso inofensivo do KRDC/Qt Wayland ao alternar foco em fullscreen
# ("Trying to disable ... but 0x0 is focused"): silencia só essa categoria de warning,
# mantendo os demais logs do Qt intactos.
log_rules="${QT_LOGGING_RULES:-}"
if [ -n "$log_rules" ]; then
  log_rules="${log_rules};qt.qpa.wayland.textinput.warning=false"
else
  log_rules="qt.qpa.wayland.textinput.warning=false"
fi

exec flatpak run --env="QT_LOGGING_RULES=${log_rules}" org.kde.krdc --fullscreen "vnc://127.0.0.1:${VM_VNC_PORT:-5900}"
