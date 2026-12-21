#!/bin/bash
# Bit Cubo OS — screenshot de região com anotação (Satty, GTK4).
# Pipeline DMS: dms screenshot region --stdout | satty. Sem Satty instalado
# (first-boot ainda não rodou), cai no screenshot region nativo do DMS.
set -euo pipefail
if flatpak list --app --columns=application 2>/dev/null | grep -qx org.satty.Satty; then
  dms screenshot region --stdout | flatpak run org.satty.Satty -f -
else
  dms screenshot region
fi
