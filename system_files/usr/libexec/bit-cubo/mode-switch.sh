#!/bin/bash
# Hook do Noctalia (theme_mode_changed): GTK segue o modo light/dark da casa.
# Preserva quaisquer outras chaves que o usuário tenha nos settings.ini.
set -euo pipefail
mode="${NOCTALIA_THEME_MODE:-dark}"
cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
if [ "$mode" = "light" ]; then
  icons=Papirus-Light; dark=false
else
  icons=Papirus-Dark; dark=true
fi
for v in 3.0 4.0; do
  d="$cfg/gtk-$v"
  mkdir -p "$d"
  f="$d/settings.ini"
  touch "$f"
  grep -q '^\[Settings\]' "$f" || printf '[Settings]\n' >> "$f"
  sed -i -E '/^(gtk-application-prefer-dark-theme|gtk-icon-theme-name|gtk-cursor-theme-name|gtk-cursor-theme-size)=/d' "$f"
  cat >> "$f" <<EOF
gtk-application-prefer-dark-theme=$dark
gtk-icon-theme-name=$icons
gtk-cursor-theme-name=BitCubo
gtk-cursor-theme-size=24
EOF
done