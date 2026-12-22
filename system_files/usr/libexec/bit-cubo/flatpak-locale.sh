#!/bin/bash
# Bit Cubo OS — locales padrão en+pt para Flatpaks da instalação system.
# O config fica em /var/lib/flatpak/repo/config (xa.languages); como /var não
# propaga em rebase bootc, o oneshot de boot aplica o padrão se ainda não houver
# escolha explícita. "pt" cobre pt_BR no subpath da extensão Locale.
set -euo pipefail

command -v flatpak >/dev/null 2>&1 || exit 0

langs="$(flatpak config --system --get languages 2>/dev/null || true)"
if [ -z "$langs" ] || [ "$langs" = "*unset*" ]; then
  flatpak config --system --set languages "en;pt"
fi
