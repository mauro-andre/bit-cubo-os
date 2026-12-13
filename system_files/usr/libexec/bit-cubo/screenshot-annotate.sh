#!/bin/bash
# Bit Cubo OS — screenshot de região com anotação (Satty, GTK4).
# Pipeline wlroots: grim -g "$(slurp)" | satty. Sem Satty instalado (first-boot
# ainda não rodou), cai no screenshot-region do Noctalia.
set -euo pipefail
if flatpak list --app --columns=application | grep -qx org.satty.Satty; then
  grim -g "$(slurp)" - | flatpak run org.satty.Satty -f -
else
  noctalia msg screenshot-region
fi