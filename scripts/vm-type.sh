#!/usr/bin/env bash
# Envia teclas pra VM via QMP (automação de GUI sem depender de protocolos do guest).
# Uso: scripts/vm-type.sh "texto"  |  scripts/vm-type.sh --key ret
set -euo pipefail
cd "$(dirname "$0")/.."
SOCK=output/vm-qmp.sock

python3 - "$SOCK" "$@" <<'PY'
import json, socket, sys, time

sock_path = sys.argv[1]
args = sys.argv[2:]

SPECIAL = {"ret": "ret", "esc": "esc", "tab": "tab", "space": "spc",
           "up": "up", "down": "down", "left": "left", "right": "right",
           "backspace": "backspace", "enter": "ret"}

def qcode(ch):
    if ch in SPECIAL:
        return SPECIAL[ch]
    if ch == " ":
        return "spc"
    if ch == "/":
        return "slash"
    if ch == ".":
        return "dot"
    if ch == "-":
        return "minus"
    if ch == "_":
        return "shift+minus"
    if ch.isupper():
        return "shift+" + ch.lower()
    if ch.isdigit():
        return ch
    if ch.isalpha():
        return ch
    return None

keys = []
if args and args[0] == "--key":
    keys = [SPECIAL.get(args[1], args[1])]
else:
    text = " ".join(args)
    for ch in text:
        q = qcode(ch)
        if q:
            keys.append(q)

s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.connect(sock_path)
f = s.makefile("rw")
json.loads(f.readline())  # greeting
f.write(json.dumps({"execute": "qmp_capabilities"}) + "\n"); f.flush()
json.loads(f.readline())
for k in keys:
    parts = k.split("+")
    mods = [{"type": "qcode", "data": m} for m in parts[:-1]]
    keys_arr = mods + [{"type": "qcode", "data": parts[-1]}]
    f.write(json.dumps({"execute": "send-key", "arguments": {"keys": keys_arr}}) + "\n"); f.flush()
    json.loads(f.readline())
    time.sleep(0.05)
s.close()
print("teclas enviadas:", len(keys))
PY