#!/usr/bin/env bash
# Envia teclas pra VM via QMP do libvirt (automação de GUI).
# Uso: scripts/vm-type.sh "texto"  |  scripts/vm-type.sh --key ret
set -euo pipefail
cd "$(dirname "$0")/.."

python3 - "$@" <<'PY'
import json, subprocess, sys, time

args = sys.argv[1:]
SPECIAL = {"ret": "ret", "esc": "esc", "tab": "tab", "space": "spc",
           "up": "up", "down": "down", "left": "left", "right": "right",
           "backspace": "backspace", "enter": "ret"}

def qcode(ch):
    if ch in SPECIAL: return SPECIAL[ch]
    if ch == " ": return "spc"
    if ch == "/": return "slash"
    if ch == ".": return "dot"
    if ch == "-": return "minus"
    if ch == "_": return "shift+minus"
    if ch.isupper(): return "shift+" + ch.lower()
    if ch.isdigit() or ch.isalpha(): return ch
    return None

keys = [SPECIAL.get(args[1], args[1])] if args and args[0] == "--key" else \
       [q for q in (qcode(c) for c in " ".join(args)) if q]

for k in keys:
    parts = k.split("+")
    keys_arr = [{"type": "qcode", "data": m} for m in parts[:-1]] + [{"type": "qcode", "data": parts[-1]}]
    cmd = {"execute": "send-key", "arguments": {"keys": keys_arr}}
    subprocess.run(["virsh", "qemu-monitor-command", "bit-cubo-os", json.dumps(cmd)],
                   check=True, capture_output=True)
    time.sleep(0.05)
print("teclas enviadas:", len(keys))
PY