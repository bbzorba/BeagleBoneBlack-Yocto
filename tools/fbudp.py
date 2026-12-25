#!/usr/bin/env python3
"""Small fastboot-over-UDP client (Android fastboot protocol, UDP transport v1). Only what the first installation needs:

  fbudp.py <address> getvar <name>
  fbudp.py <address> download <file> [offset] [length]    into the board's RAM; nothing is written to a card by this tool
"""
import socket, struct, sys, time

ERROR, QUERY, INIT, FASTBOOT = 0, 1, 2, 3


class Fastboot:
    def __init__(self, host, port=5554):
        self.s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.s.connect((host, port))
        self.s.settimeout(0.5)
        self.seq = 0
        self.size = 1024
        r = self.xfer(QUERY, b"", seq=0)
        self.seq = struct.unpack(">H", r[:2])[0]
        r = self.xfer(INIT, struct.pack(">HH", 1, 1472))
        self.size = min(1472, struct.unpack(">HH", r[:4])[1]) - 4

    def xfer(self, kind, data, more=False, seq=None):
        n = self.seq if seq is None else seq
        pkt = struct.pack(">BBH", kind, int(more), n) + data
        for _ in range(60):
            self.s.send(pkt)
            end = time.time() + 0.5
            while time.time() < end:
                try:
                    r = self.s.recv(2048)
                except (socket.timeout, ConnectionRefusedError):
                    break
                if len(r) < 4:
                    continue
                k, _, rn = struct.unpack(">BBH", r[:4])
                if k == ERROR and rn == n:
                    raise RuntimeError("board: " + r[4:].decode(errors="replace"))
                if k == kind and rn == n:
                    if seq is None:
                        self.seq = (n + 1) & 0xFFFF
                    return r[4:]
        raise RuntimeError("no answer from the board")

    def send(self, data):
        for i in range(0, len(data), self.size):
            self.xfer(FASTBOOT, data[i:i + self.size], more=i + self.size < len(data))

    def answer(self):
        while True:
            r = self.xfer(FASTBOOT, b"")
            if not r:
                continue
            if r[:4] == b"INFO":
                print(r[4:].decode(errors="replace"))
                continue
            if r[:4] == b"FAIL":
                raise RuntimeError("board: " + r[4:].decode(errors="replace"))
            return r

    def command(self, text):
        self.send(text.encode())
        return self.answer()

    def download(self, data):
        r = self.command("download:%08x" % len(data))
        if r[:4] != b"DATA" or int(r[4:12], 16) != len(data):
            raise RuntimeError("board refuses the size: %r" % r)
        t = time.time()
        self.send(data)
        self.answer()
        print("%.1f MB in %.0f s" % (len(data) / 1e6, time.time() - t))


if __name__ == "__main__":
    fb = Fastboot(sys.argv[1])
    if sys.argv[2] == "getvar":
        print(fb.command("getvar:" + sys.argv[3])[4:].decode())
    elif sys.argv[2] == "download":
        with open(sys.argv[3], "rb") as f:
            f.seek(int(sys.argv[4]) if len(sys.argv) > 4 else 0)
            fb.download(f.read(int(sys.argv[5]) if len(sys.argv) > 5 else -1))
