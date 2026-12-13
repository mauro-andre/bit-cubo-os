#!/bin/bash
# Bit Cubo OS — screenshot de região com anotação (Satty, GTK4).
# Pipeline wlroots: grim -g "$(slurp)" | satty. Sem Satty instalado (first-boot
# ainda não rodou), cai no screenshot-region do Noctalia.
set -euo pipefail
if flatpak list --system --app --columns=application | grep -qx com.gabm.satty; then
  grim -g "$(slurp)" - | flatpak run com.gabm.satty -f -
else
  noctalia msg screenshot-region
fi