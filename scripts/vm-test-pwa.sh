#!/usr/bin/env bash
# Teste do fluxo PWA-first na VM (niri + Dux Shell):
#  1. cria o fixture .desktop exatamente como o Chromium escreveria ao instalar
#  2. valida: PWA aparece na busca global do spotlight → Enter lança a janela
#  3. segunda busca + Enter foca a janela existente (single-instance)
# Uso: scripts/vm-test-pwa.sh [url] [nome]
set -euo pipefail
cd "$(dirname "$0")/.."
URL="${1:-https://example.com}"
NAME="${2:-Example PWA}"
ENV='export XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus; export WAYLAND_DISPLAY=$(basename $(ls /run/user/1000/wayland-* 2>/dev/null | head -1)); export NIRI_SOCKET=$(ls /run/user/1000/niri*.sock 2>/dev/null | head -1)'

# Limpa janelas/arquivos de teste anteriores.
scripts/vm-ssh.sh "$ENV; pkill -f '[c]hromium-browser.*--app=' 2>/dev/null || true; rm -f ~/.local/share/applications/chrome-e2etestpwa-Default.desktop"
sleep 1

echo "→ abrindo janela-app do Chromium: $URL"
scripts/vm-ssh.sh "$ENV; nohup chromium-browser --disable-gpu --app=$URL >/tmp/chromium-app.log 2>&1 & sleep 1"
sleep 9

echo "→ descobrindo app_id no niri"
WINDOWS=$(scripts/vm-ssh.sh "$ENV; niri msg --json windows")
APPID=$(echo "$WINDOWS" | jq -r '.[] | select((.app_id // "") | test("^chrome-")) | .app_id' | head -1)
if [[ -z "$APPID" ]]; then
  echo "erro: nenhuma janela chrome-* encontrada. Janelas:" >&2
  echo "$WINDOWS" | jq -r '.[].app_id' >&2
  exit 1
fi
echo "  app_id: $APPID"
WIN_ID=$(echo "$WINDOWS" | jq -r --arg a "$APPID" '.[] | select(.app_id == $a) | .id' | head -1)

echo "→ fechando a janela pra testar o lançamento pelo launcher"
scripts/vm-ssh.sh "$ENV; niri msg action close-window --id $WIN_ID >/dev/null 2>&1 || pkill -f '[c]hromium-browser.*--app='"
sleep 2

echo "→ criando .desktop fixture (como o Chromium escreveria)"
scripts/vm-ssh.sh "mkdir -p ~/.local/share/applications ~/.local/share/icons/hicolor/256x256/apps
cp /usr/share/bit-cubo/assets/icon-teal.png ~/.local/share/icons/hicolor/256x256/apps/${APPID}.png
cat > ~/.local/share/applications/${APPID}.desktop <<EOF
[Desktop Entry]
Type=Application
Name=${NAME}
Exec=chromium-browser --disable-gpu --app=${URL} %U
Icon=${APPID}
StartupWMClass=${APPID}
Terminal=false
Categories=Network;
EOF"

echo "→ aguardando scan do daemon (5s) + abrindo o spotlight"
# Em VM com autologin (sem senha no PAM) o Chromium pode abrir o gcr-prompter
# pedindo pra criar o keyring; no login normal pelo greeter ele é destravado pelo PAM.
scripts/vm-ssh.sh 'pkill -f "[g]cr-prompter" 2>/dev/null || true'
sleep 7
scripts/vm-shot.sh pwa-0-desktop
scripts/vm-ssh.sh "$ENV; dms ipc call spotlight toggle"
sleep 1.5
scripts/vm-type.sh --text "Example"
sleep 2
scripts/vm-shot.sh pwa-1-search
scripts/vm-type.sh --key ret
sleep 6
scripts/vm-shot.sh pwa-2-launch

echo "→ segunda busca: Enter deve focar a janela existente"
WINDOWS=$(scripts/vm-ssh.sh "$ENV; niri msg --json windows")
COUNT1=$(echo "$WINDOWS" | jq --arg a "$APPID" '[.[] | select(.app_id == $a)] | length')
if [[ "$COUNT1" -lt 1 ]]; then
  echo "erro: PWA não abriu pelo launcher" >&2
  exit 1
fi
scripts/vm-ssh.sh "$ENV; dms ipc call spotlight toggle"
sleep 1.5
scripts/vm-type.sh --text "Example"
sleep 2
scripts/vm-type.sh --key ret
sleep 2
scripts/vm-shot.sh pwa-3-focus
WINDOWS=$(scripts/vm-ssh.sh "$ENV; niri msg --json windows")
COUNT2=$(echo "$WINDOWS" | jq --arg a "$APPID" '[.[] | select(.app_id == $a)] | length')
echo "  janelas do PWA: depois do launch=$COUNT1, depois do focus=$COUNT2"
if [[ "$COUNT1" -ne "$COUNT2" ]]; then
  echo "erro: single-instance falhou (abriu janela duplicada)" >&2
  exit 1
fi
echo "✓ fluxo PWA executado; screenshots em output/shots/pwa-*.png"
