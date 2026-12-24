#!/bin/bash
# Bit Cubo OS — lista apps web/PWAs instalados como JSON.
# Fontes: bitcubo-webd (apps do Bit Cubo Web) + Chromium (chrome-*.desktop legados).
# Usado pelo plugin DMS bitcuboPwa (surface launcher).
set -euo pipefail
dir="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
shopt -s nullglob
files=("$dir"/chrome-*.desktop)

desktop_key() {
  # Lê uma chave do grupo [Desktop Entry] (primeira ocorrência).
  awk -v key="$2" '
    BEGIN { in_entry = 0 }
    /^\[Desktop Entry\]/ { in_entry = 1; next }
    /^\[/ { in_entry = 0 }
    in_entry && index($0, key "=") == 1 { sub("^" key "=", ""); print; exit }
  ' "$1"
}

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

for f in "${files[@]}"; do
  base="$(basename "$f")"
  desktop_id="${base%.desktop}"
  name="$(desktop_key "$f" Name)"
  [ -n "$name" ] || continue
  icon="$(desktop_key "$f" Icon)"
  # Resolve nome de tema pro caminho absoluto (o DMS renderiza melhor como imagem).
  if [ -n "$icon" ] && [[ "$icon" != /* ]]; then
    baseicon="${icon%.png}"
    baseicon="${baseicon%.svg}"
    baseicon="${baseicon%.xpm}"
    found=""
    for d in "${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor" \
             "/usr/share/icons/hicolor" "/usr/share/pixmaps"; do
      [ -d "$d" ] || continue
      found="$(find "$d" -maxdepth 4 \( -name "${baseicon}.png" -o -name "${baseicon}.svg" -o -name "${baseicon}.xpm" \) 2>/dev/null | head -n1)"
      [ -n "$found" ] && break
    done
    [ -n "$found" ] && icon="$found"
  fi
  wm="$(desktop_key "$f" StartupWMClass)"
  [ -n "$wm" ] || wm="$desktop_id"
  # appid = parte entre "chrome-" e o último "-<profile>"
  appid="$desktop_id"
  if [[ "$desktop_id" =~ ^chrome-(.+)-([A-Za-z0-9]+)$ ]]; then
    appid="${BASH_REMATCH[1]}"
  fi
  jq -cn \
    --arg id "$appid" \
    --arg name "$name" \
    --arg icon "$icon" \
    --arg wm "$wm" \
    --arg desktop_id "$desktop_id" \
    '{id:$id, name:$name, icon:$icon, wm_class:$wm, desktop_id:$desktop_id, source:"chromium"}' >> "$tmp"
done

# Apps registrados pelo bitcubo-webd (Bit Cubo Web). Mantém os PWAs antigos do
# Chromium acima durante a transição; novos apps usam bitcubo-web app <slug>.
if command -v bitcubo-web >/dev/null 2>&1; then
  if apps="$(bitcubo-web apps --json 2>/dev/null)"; then
    if [ -n "$apps" ] && [ "$apps" != "[]" ]; then
      jq -c '.[]? | {
        id: .app_id,
        slug: .slug,
        name: .name,
        icon: .icon_path,
        wm_class: .app_id,
        desktop_id: ((.desktop_file // "") | split("/") | last | sub("\\.desktop$"; "")),
        url: .start_url,
        source: "bitcubo-web"
      }' <<< "$apps" >> "$tmp" || true
    fi
  fi
fi

jq -s '.' "$tmp"
