#!/usr/bin/env python3
"""First installation: writes the whole SD card image over Ethernet, controlled over the serial console.

usage: install.py <board address> <image.wic> <bridge folder>

The board must show the prompt of the installer U-Boot ("install=>"). Every 64 MiB block: clear the RAM, send the parts
that are not zero (fastboot over UDP), compare CRC-32, write to the SD card (mmc 0), read back, compare CRC-32 again.
The internal memory (mmc 1) is never touched.
"""
import os, re, sys, time, zlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fbudp import Fastboot

addr, image, bridge = sys.argv[1:4]
LOG, SEND = f"{bridge}/console.log", f"{bridge}/send"
RAM, BACK, BLOCK, PIECE = 0x82000000, 0x88000000, 64 << 20, 1 << 20


def type_in(text):
    with open(f"{SEND}/x.tmp", "w") as f:
        f.write(text)
    os.rename(f"{SEND}/x.tmp", f"{SEND}/x.txt")


def cmd(line, wait="install=> $", limit=120):
    start = os.path.getsize(LOG)
    type_in(line + "\r")
    end = time.time() + limit
    while time.time() < end:
        time.sleep(0.1)
        with open(LOG, "rb") as f:
            f.seek(start)
            out = f.read().decode("latin-1").replace("\r", "")
        if re.search(wait, out):
            return out
    raise SystemExit(f"no answer to '{line}':\n{out}")


def crc(where, size):
    return re.search(r"==> ([0-9a-f]{8})", cmd(f"crc32 {where:#x} {size:#x}")).group(1)


size = os.path.getsize(image)
assert size % 512 == 0
out = cmd("mmc dev 0") + cmd("mmc info")
if "mmc0 is current device" not in out or "SD version" not in out:
    raise SystemExit("no SD card in slot 0:\n" + out)
cmd("setenv autoload no")
if "DHCP client bound" not in cmd("dhcp", limit=60):
    raise SystemExit("no address")
t0 = time.time()
with open(image, "rb") as f:
    for pos in range(0, size, BLOCK):
        data = f.read(BLOCK)
        want = "%08x" % zlib.crc32(data)
        cmd(f"mw.l {RAM:#x} 0 {BLOCK // 4:#x}")
        used = [i for i in range(0, len(data), PIECE) if any(data[i:i + PIECE])]
        while used:
            first = last = used.pop(0)
            while used and used[0] == last + PIECE:
                last = used.pop(0)
            part = data[first:last + PIECE]
            cmd(f"fastboot -l {RAM + first:#x} -s {len(part):#x} udp", "Listening for fastboot command")
            Fastboot(addr).download(part)
            cmd("\x03")
        if crc(RAM, len(data)) != want:
            raise SystemExit(f"block at {pos}: damaged on the way, nothing of it written")
        a, n = pos // 512, len(data) // 512
        w = cmd(f"mmc dev 0; mmc write {RAM:#x} {a:#x} {n:#x}")
        cmd(f"mmc read {BACK:#x} {a:#x} {n:#x}")
        if f"{n} blocks written: OK" not in w or crc(BACK, len(data)) != want:
            raise SystemExit(f"block at {pos}: the card did not keep it\n{w}")
        print(f"{(pos + len(data)) >> 20:5} of {size >> 20} MiB written and checked, {time.time() - t0:.0f} s", flush=True)
print(cmd("mmc rescan; part list mmc 0"))
