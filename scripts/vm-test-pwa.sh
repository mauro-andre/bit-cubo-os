#!/usr/bin/env bash
# Teste do fluxo PWA-first na VM:
#  1. abre uma janela-app real do Chromium (--app=URL, mesmo tipo de janela de PWA)
#  2. descobre o app_id via IPC do Umbriel
#  3. cria o .desktop exatamente como o Chromium escreveria ao instalar (fixture de teste)
#  4. valida: taskbar com ícone, launcher provider /pwa com resultado, Enter = focus
# Uso: scripts/vm-test-pwa.sh [url] [nome]
set -euo pipefail
cd "$(dirname "$0")/.."
URL="${1:-https://example.com}"
NAME="${2:-Example PWA}"
ENV='export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus'

echo "→ abrindo janela-app do Chromium: $URL"
# --disable-gpu: só VM (rendering por software); hardware real não precisa.
scripts/vm-ssh.sh "$ENV; nohup chromium-browser --disable-gpu --app=$URL >/tmp/chromium-app.log 2>&1 & sleep 1"
sleep 8

echo "→ descobrindo app_id via Umbriel IPC"
WINDOWS=$(scripts/vm-ssh.sh "$ENV; umbriel windows --json")
APPID=$(echo "$WINDOWS" | jq -r '(if type == "array" then . else .windows end)[] | select((.app_id // "") | test("^chrome-.+-")) | .app_id' | head -1)
if [[ -z "$APPID" ]]; then
  echo "erro: nenhuma janela chrome-* encontrada. Janelas:" >&2
  echo "$WINDOWS" | jq -r '(if type == "array" then . else .windows end)[].app_id' >&2
  exit 1
fi
echo "  app_id: $APPID"

echo "→ criando .desktop fixture (como o Chromium escreveria)"
scripts/vm-ssh.sh "mkdir -p ~/.local/share/applications && cat > ~/.local/share/applications/${APPID}.desktop <<EOF
[Desktop Entry]
Type=Application
Name=${NAME}
Exec=chromium-browser --disable-gpu --app=${URL} %U
Icon=/usr/share/bit-cubo/assets/icon-branca.png
StartupWMClass=${APPID}
Terminal=false
Categories=Network;
EOF"

echo "→ aguardando scan do service (5s) + render"
sleep 7
scripts/vm-shot.sh pwa-1-taskbar

echo "→ launcher no provider /pwa"
scripts/vm-ssh.sh "$ENV; noctalia msg panel-open launcher /pwa"
sleep 2
scripts/vm-shot.sh pwa-2-launcher

echo "→ Enter ativa o resultado (focus na janela existente)"
scripts/vm-type.sh --key ret
sleep 2
scripts/vm-shot.sh pwa-3-focus

echo "✓ fluxo PWA executado; screenshots em output/shots/pwa-*.png"