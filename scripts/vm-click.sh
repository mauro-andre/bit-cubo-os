#!/usr/bin/env bash
# Clique do mouse na VM local via QMP (tablet USB absoluto; console 1280x800).
# Uso: scripts/vm-click.sh <x> <y> [left|right|middle]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
exec python3 scripts/vm/qmp.py "${VM_QMP_SOCK:-$ROOT/output/vm/qmp.sock}" click "$@"
