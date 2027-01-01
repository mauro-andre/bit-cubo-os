#!/bin/bash
# Bit Cubo OS — watcher de clipboard (cliphist): histórico de texto e imagem.
# Reiniciado pelo systemd se um dos wl-paste --watch sair.
set -u
pids=()
cleanup() {
  kill "${pids[@]}" 2>/dev/null || true
  wait 2>/dev/null || true
}
trap cleanup EXIT TERM INT

wl-paste --type text --watch cliphist store &
pids+=("$!")
wl-paste --type image --watch cliphist store &
pids+=("$!")

# Sai com erro quando qualquer wl-paste terminar: Restart=on-failure recria os dois.
wait -n "${pids[@]}"
exit 1
