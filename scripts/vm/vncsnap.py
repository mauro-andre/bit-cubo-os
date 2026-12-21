#!/usr/bin/env python3
"""Captura um frame do servidor VNC do QEMU (RFB 3.8, encoding raw) -> PPM.

Uso: vncsnap.py <host> <port> <saida.ppm>
Sem dependências externas (só stdlib).
"""
import socket
import struct
import sys


def recv_exact(sock, n):
    buf = b""
    while len(buf) < n:
        chunk = sock.recv(n - len(buf))
        if not chunk:
            raise RuntimeError("conexão VNC fechada")
        buf += chunk
    return buf


def main():
    host = sys.argv[1] if len(sys.argv) > 1 else "127.0.0.1"
    port = int(sys.argv[2]) if len(sys.argv) > 2 else 5900
    out = sys.argv[3] if len(sys.argv) > 3 else "screen.ppm"

    s = socket.create_connection((host, port), 5)
    s.settimeout(10)
    banner = recv_exact(s, 12).decode("ascii", "replace").strip()
    if not banner.startswith("RFB "):
        raise RuntimeError("protocolo VNC inesperado: " + banner)
    # Responde com a mesma versão (aceita 3.8/3.7).
    s.sendall(b"RFB 003.008\n")
    ntypes = recv_exact(s, 1)[0]
    if ntypes == 0:
        raise RuntimeError("VNC não ofereceu tipos de segurança")
    sec = recv_exact(s, ntypes)
    if 1 not in sec:
        raise RuntimeError("VNC pede autenticação (tipos=%r)" % list(sec))
    s.sendall(bytes([1]))
    # SecurityResult (3.8) — 0 = OK
    res = struct.unpack(">I", recv_exact(s, 4))[0]
    if res != 0:
        raise RuntimeError("VNC recusou a conexão (SecurityResult=%d)" % res)
    # ClientInit: shared=1
    s.sendall(bytes([1]))
    # ServerInit
    width, height = struct.unpack(">HH", recv_exact(s, 4))
    bpp, depth, big_endian, true_color = struct.unpack(">BBBB", recv_exact(s, 4))
    rmax, gmax, bmax = struct.unpack(">HHH", recv_exact(s, 6))
    rshift, gshift, bshift = struct.unpack(">BBB", recv_exact(s, 3))
    recv_exact(s, 3)  # padding
    namelen = struct.unpack(">I", recv_exact(s, 4))[0]
    recv_exact(s, namelen)
    if not true_color or bpp != 32:
        raise RuntimeError(f"formato VNC não suportado: bpp={bpp} truecolor={true_color}")

    # SetEncodings: raw (0)
    s.sendall(struct.pack(">BBH", 2, 0, 1) + struct.pack(">i", 0))
    # FramebufferUpdateRequest: incremental=0, full frame
    s.sendall(struct.pack(">BBHHHH", 3, 0, 0, 0, width, height))

    pixels = bytearray(width * height * 4)
    while True:
        msg_type = recv_exact(s, 1)[0]
        if msg_type == 0:  # FramebufferUpdate
            recv_exact(s, 1)  # padding
            nrects = struct.unpack(">H", recv_exact(s, 2))[0]
            for _ in range(nrects):
                x, y, w, h, enc = struct.unpack(">HHHHi", recv_exact(s, 12))
                if enc != 0:
                    raise RuntimeError(f"encoding VNC não suportado: {enc}")
                data = recv_exact(s, w * h * 4)
                for row in range(h):
                    src = row * w * 4
                    dst = ((y + row) * width + x) * 4
                    pixels[dst:dst + w * 4] = data[src:src + w * 4]
            break
        elif msg_type == 1:  # SetColourMapEntries
            recv_exact(s, 1)
            n = struct.unpack(">H", recv_exact(s, 2))[0]
            recv_exact(s, n * 6)
        elif msg_type == 2:  # Bell
            continue
        elif msg_type == 3:  # ServerCutText
            recv_exact(s, 3)
            n = struct.unpack(">I", recv_exact(s, 4))[0]
            recv_exact(s, n)
        else:
            raise RuntimeError(f"mensagem VNC inesperada: {msg_type}")

    def scale(v, mx, target=255):
        return (v * target + mx // 2) // mx if mx else 0

    # Escreve PPM P6 (RGB). O framebuffer do VNC vem em little-endian BGRX.
    rgb = bytearray(width * height * 3)
    for i in range(width * height):
        off = i * 4
        px = pixels[off:off + 4]
        if big_endian:
            val = struct.unpack(">I", px)[0]
        else:
            val = struct.unpack("<I", px)[0]
        r = (val >> rshift) & rmax
        g = (val >> gshift) & gmax
        b = (val >> bshift) & bmax
        rgb[i * 3] = scale(r, rmax)
        rgb[i * 3 + 1] = scale(g, gmax)
        rgb[i * 3 + 2] = scale(b, bmax)
    with open(out, "wb") as f:
        f.write(f"P6\n{width} {height}\n255\n".encode())
        f.write(rgb)


if __name__ == "__main__":
    main()
