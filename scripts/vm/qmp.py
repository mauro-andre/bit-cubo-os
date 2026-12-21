#!/usr/bin/env python3
"""Cliente QMP mínimo pra VM local do Bit Cubo OS (socket em output/vm/qmp.sock).

Subcomandos:
  screendump <caminho.ppm>   captura a tela via QMP
  type <teclas...>           envia teclas (uma por argumento; ex.: meta+r, ret)
  key <tecla>                alias de type com uma tecla
  powerdown                  pede shutdown ACPI
"""
import json
import socket
import sys
import time

SOCK = sys.argv[1] if len(sys.argv) > 1 else "output/vm/qmp.sock"
CMD = sys.argv[2] if len(sys.argv) > 2 else ""

SPECIAL = {
    "ret": "ret", "enter": "ret", "esc": "esc", "tab": "tab", "spc": "spc",
    "space": "spc", "up": "up", "down": "down", "left": "left", "right": "right",
    "backspace": "backspace", "delete": "delete", "home": "home", "end": "end",
    "pgup": "pgup", "pgdn": "pgdn", "comma": "comma", "dot": "dot",
    "slash": "slash", "minus": "minus", "equal": "equal", "print": "sysrq",
    "super": "meta_l", "meta": "meta_l", "ctrl": "ctrl", "alt": "alt_l",
    "shift": "shift",
}


class QMP:
    def __init__(self, path):
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.settimeout(10)
        self.sock.connect(path)
        self.buf = b""
        self._read_msg()  # greeting
        self.cmd("qmp_capabilities")

    def _read_msg(self):
        while b"\n" not in self.buf:
            chunk = self.sock.recv(65536)
            if not chunk:
                raise RuntimeError("QMP socket fechado")
            self.buf += chunk
        line, self.buf = self.buf.split(b"\n", 1)
        return json.loads(line)

    def cmd(self, execute, arguments=None):
        msg = {"execute": execute}
        if arguments:
            msg["arguments"] = arguments
        self.sock.sendall(json.dumps(msg).encode() + b"\n")
        while True:
            resp = self._read_msg()
            if "event" in resp:
                continue
            if "error" in resp:
                raise RuntimeError(f"{execute}: {resp['error']}")
            if resp.get("return") is not None or "return" in resp:
                return resp.get("return")


def qcode(token):
    tok = token.lower()
    if tok in SPECIAL:
        return SPECIAL[tok]
    if len(tok) == 1:
        ch = token  # preserva maiúscula p/ shift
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
        if ch == "=":
            return "equal"
        if ch == ",":
            return "comma"
        if ch.isupper():
            return "shift+" + ch.lower()
        if ch.isdigit() or ch.isalpha():
            return ch
    return tok


def parse_key(spec):
    # combos separados por "+"; a última parte é a tecla.
    # Atenção: letras maiúsculas sozinhas viram shift+letra.
    if len(spec) == 1 and spec.isupper():
        return ["shift", spec.lower()]
    parts = spec.split("+")
    out = []
    for i, p in enumerate(parts):
        q = qcode(("+" if p == "" and i < len(parts) - 1 else p))
        if p == "":
            continue
        if i < len(parts) - 1:
            out.append(qcode(p))
        else:
            # tecla final: se for maiúscula, shift
            if len(p) == 1 and p.isupper():
                out.extend(["shift", p.lower()])
            else:
                if "+" in q:
                    out.extend(q.split("+"))
                else:
                    out.append(q)
    return out


def main():
    if CMD == "screendump":
        q = QMP(SOCK)
        q.cmd("screendump", {"filename": sys.argv[3]})
    elif CMD in ("type", "key"):
        q = QMP(SOCK)
        specs = sys.argv[3:]
        if CMD == "key":
            specs = [sys.argv[3]]
        # texto contínuo: cada arg é uma tecla; se --text, envia caractere a caractere
        if specs and specs[0] == "--text":
            tokens = list(" ".join(specs[1:]))
        else:
            tokens = specs
        for tok in tokens:
            keys = [{"type": "qcode", "data": k} for k in parse_key(tok)]
            q.cmd("send-key", {"keys": keys, "hold-time": 40})
            time.sleep(0.04)
    elif CMD == "click":
        # click <x> <y> [left|right|middle] — coords na resolução do console (1280x800)
        q = QMP(SOCK)
        x = float(sys.argv[3])
        y = float(sys.argv[4])
        button = sys.argv[5] if len(sys.argv) > 5 else "left"
        w = float(sys.argv[6]) if len(sys.argv) > 6 else 1280.0
        h = float(sys.argv[7]) if len(sys.argv) > 7 else 800.0
        ax = max(0, min(0x7FFF, int(x * 0x7FFF / w)))
        ay = max(0, min(0x7FFF, int(y * 0x7FFF / h)))
        q.cmd("input-send-event", {"events": [
            {"type": "abs", "data": {"axis": "x", "value": ax}},
            {"type": "abs", "data": {"axis": "y", "value": ay}},
        ]})
        time.sleep(0.08)
        q.cmd("input-send-event", {"events": [
            {"type": "btn", "data": {"down": True, "button": button}},
        ]})
        time.sleep(0.05)
        q.cmd("input-send-event", {"events": [
            {"type": "btn", "data": {"down": False, "button": button}},
        ]})
    elif CMD == "powerdown":
        QMP(SOCK).cmd("system_powerdown")
    else:
        raise SystemExit(f"uso: {sys.argv[0]} <sock> <screendump|type|key|powerdown> ...")


if __name__ == "__main__":
    main()
