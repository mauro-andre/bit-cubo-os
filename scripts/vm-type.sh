#!/usr/bin/env bash
# Envia teclas pra VM local via QMP.
# Uso: scripts/vm-type.sh "texto"  |  scripts/vm-type.sh --key ret
#      scripts/vm-type.sh --key meta+r   |  scripts/vm-type.sh --text "texto com espaços"
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
SOCK="${VM_QMP_SOCK:-$ROOT/output/vm/qmp.sock}"
if [[ "${1:-}" == "--key" ]]; then
  python3 scripts/vm/qmp.py "$SOCK" key "${2:?uso: vm-type.sh --key <tecla>}"
elif [[ "${1:-}" == "--text" ]]; then
  python3 scripts/vm/qmp.py "$SOCK" type --text "${2:-}"
else
  python3 scripts/vm/qmp.py "$SOCK" type --text "$*"
fi
