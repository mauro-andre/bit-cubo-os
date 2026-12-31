#!/bin/bash
# Bit Cubo OS — abre um PWA: foca a janela existente no niri ou lança pelo .desktop.
# Uso: pwa-open.sh [--new] <desktop_id>   (ex.: chrome-abcdef-Default)
set -euo pipefail
new_window=0
if [ "${1:-}" = "--new" ]; then
  new_window=1
  shift
fi
desktop_id="${1:-}"
[ -n "$desktop_id" ] || exit 1
dir="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
file="$dir/${desktop_id}.desktop"
[ -f "$file" ] || exit 1

desktop_key() {
  awk -v key="$2" '
    BEGIN { in_entry = 0 }
    /^\[Desktop Entry\]/ { in_entry = 1; next }
    /^\[/ { in_entry = 0 }
    in_entry && index($0, key "=") == 1 { sub("^" key "=", ""); print; exit }
  ' "$1"
}

if [ "$new_window" -eq 0 ]; then
  wm="$(desktop_key "$file" StartupWMClass)"
  [ -n "$wm" ] || wm="$desktop_id"

  # Janela PWA já rodando? app_id do Chromium = StartupWMClass (chrome-<appid>-<perfil>).
  win_id="$(niri msg --json windows 2>/dev/null \
    | jq -r --arg wm "$wm" '.[] | select((.app_id // "") == $wm) | .id' | head -n1)"
  if [ -n "${win_id:-}" ]; then
    niri msg action focus-window --id "$win_id" >/dev/null
    exit 0
  fi

  # Fallback por appid (caso o .desktop não declare StartupWMClass ou o perfil mude).
  appid=""
  if [[ "$desktop_id" =~ ^chrome-(.+)-([A-Za-z0-9]+)$ ]]; then
    appid="${BASH_REMATCH[1]}"
  fi
  if [ -n "$appid" ]; then
    win_id="$(niri msg --json windows 2>/dev/null \
      | jq -r --arg pat "^chrome-${appid}-[A-Za-z0-9]+$" \
          '.[] | select((.app_id // "") | test($pat)) | .id' | head -n1)"
    if [ -n "${win_id:-}" ]; then
      niri msg action focus-window --id "$win_id" >/dev/null
      exit 0
    fi
  fi
fi

# Não está rodando: lança pelo desktop entry (gtk-launch resolve TryExec/Exec/DBus).
if command -v gtk-launch >/dev/null 2>&1; then
  exec gtk-launch "$desktop_id"
fi
exec_line="$(desktop_key "$file" Exec)"
[ -n "$exec_line" ] || exit 1
read -r -a argv <<< "$(printf '%s' "$exec_line" | sed -E 's/ ?%[fFuUdDnNickvm]//g')"
exec "${argv[@]}"
