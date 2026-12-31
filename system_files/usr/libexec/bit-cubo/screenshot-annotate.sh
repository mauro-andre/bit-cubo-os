#!/bin/bash
# Bit Cubo OS — screenshot de região com anotação (Satty, GTK4).
# Com Satty: grim+slurp -> Satty. Sem Satty: abre a UI nativa de screenshot do niri.
set -euo pipefail
if flatpak list --app --columns=application 2>/dev/null | grep -qx org.satty.Satty \
   && command -v grim >/dev/null 2>&1 && command -v slurp >/dev/null 2>&1; then
  geom="$(slurp || true)"
  [ -n "$geom" ] || exit 0
  grim -g "$geom" - | flatpak run org.satty.Satty -f -
else
  exec niri msg action screenshot
fi
