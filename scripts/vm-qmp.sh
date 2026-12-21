#!/usr/bin/env bash
# Cliente QMP da VM local (wrapper do qmp.py com o socket padrão do projeto).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
exec python3 "$ROOT/scripts/vm/qmp.py" "${VM_QMP_SOCK:-$ROOT/output/vm/qmp.sock}" "$@"
