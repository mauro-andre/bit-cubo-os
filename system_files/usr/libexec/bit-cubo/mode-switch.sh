#!/bin/bash
# Hook do Noctalia (theme_mode_changed): GTK + wallpaper seguem o modo light/dark.
# Preserva quaisquer outras chaves que o usuário tenha nos settings.ini.
set -euo pipefail
# Chamado pelo hook (env NOCTALIA_THEME_MODE) ou no startup (ExecStartPost do
# noctalia): sem env, consulta o modo resolvido — cobre boot com modo light salvo.
mode="${NOCTALIA_THEME_MODE:-}"
if [ -z "$mode" ]; then
  for _ in 1 2 3 4 5; do
    mode=$(noctalia msg theme-mode-get 2>/dev/null || true)
    [ -n "$mode" ] && break
    sleep 1
  done
fi
mode="${mode:-dark}"
cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
if [ "$mode" = "light" ]; then
  icons=Papirus-Light; dark=false
  wp=/usr/share/bit-cubo/wallpapers/light/bit-cubo-light.png
else
  icons=Papirus-Dark; dark=true
  wp=/usr/share/bit-cubo/wallpapers/dark/bit-cubo-dark.png
fi

# Wallpaper da marca por modo — só troca se o atual ainda é um wallpaper da casa
# (quem escolheu wallpaper próprio não tem a personalização sobrescrita).
cur=$(noctalia msg wallpaper-get 2>/dev/null || true)
case "$cur" in
  /usr/share/bit-cubo/wallpapers/*) noctalia msg wallpaper-set "$wp" >/dev/null 2>&1 || true ;;
esac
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