# BeagleBoneBlack-Yocto

Small, hardened Linux for the **BeagleBone Black**, built with Yocto 6.0 (wrynose). It is the study room node of my home network:
Ethernet, no Wi-Fi, reports its state over MQTT/TLS to the Live Lab page and watches the other nodes.

How it is built, started and debugged inside, with block and sequence diagrams: [ARCHITECTURE.md](ARCHITECTURE.md).

## How updates work

The card has two copies of the system (A and B) and a data partition. An update goes over Ethernet into the copy that is not
running; U-Boot then starts it as a trial.

```
PC: make flash --SSH--> RAUC checks the signature --> writes the other copy --> restart
U-Boot: takes one of 3 tries --> new system --> address + SSH within 2 min? --yes--> confirmed
                                                      \--no / no start --> back to the old copy
```

U-Boot itself never listens on the network: at that stage nothing could check who is sending.

## Use

```
make keys      # once: signing keys + SSH key in keys/ (git-ignored, back them up)
make fetch     # pinned Yocto sources
make build     # image + signed update
make emu       # start, update and all ways back, tested in QEMU
make sdcard    # build/bbb-sdcard.img for the first start
make flash BOARD=<address>
make ssh BOARD=<address>
```

First start, either way:
- **Card reader:** write `build/bbb-sdcard.img` to a microSD card.
- **No card reader, over Ethernet:** needs the serial console. `u-boot-install.uimg` goes over the serial line into RAM (YMODEM) and
  starts from there; `tools/install.py` then sends the image over Ethernet, block by block, with a checksum in RAM and again after
  reading the card back (1.35 GB in 5 minutes). This U-Boot accepts data from the network, so it is never stored on the card.
  `tools/console-bridge.ps1` is the serial console on a Windows PC.

The chip starts from the internal memory (eMMC) first. To start from the card: hold **S2** while the power comes on, or clear the old
first-stage loader once (sector 256 of the eMMC; save it first, writing it back restores the old order).

## What it reports

`bbb-node` starts with the system and publishes once a minute to `<prefix>/study_room/state`:

| field | meaning |
|---|---|
| `sys` | running copy (A/B), CPU, memory, data partition, Ethernet speed, seconds from kernel start to "healthy" |
| `net` | answer time of the MQTT broker, minutes without it in the last 24 h |
| `up` | how much of the last 24 h the hub, the living room node and the bathroom node were online, in % |
| `sec` | access attempts blocked by the firewall in the last 24 h (broadcasts do not count) |
| `upd` | updates that stayed, updates that were taken back |

The 24 h values survive restarts and updates. The broker is public: no names, addresses or keys in the messages.

## Tested

`make emu` (QEMU, 36 checks) and on the board, 2026-12-25:

| case | result on the board |
|---|---|
| signed update over Ethernet | installed in 19 s, back online after 77-105 s, SSH identity kept |
| new kernel hangs | watchdog reset 3 times, then back to the old system without help (about 4.5 minutes) |

Only in the emulator: changed update refused, foreign signature refused, kernel file destroyed, new system without network.
Not tested: power cut while an update is written, long-term run.

## Hardening

| what | how |
|---|---|
| system partition | read-only; settings and keys that must survive live on `/data` (`noexec,nosuid,nodev`) |
| login | SSH with an Ed25519 key for `admin` only; no password exists, root cannot log in |
| updates | RAUC bundles, signed (ECDSA P-384): the signature is checked before anything is written, the content (dm-verity) while it is written; an unfinished copy cannot start |
| firewall | everything incoming is dropped except SSH from private networks, ping (5/s) and DHCP; IPv6 off; without a firewall the network does not start |
| kernel | no /dev/mem, kexec or kcore; stack protector, FORTIFY, usercopy checks, memory cleared on allocation, no unprivileged BPF |
| programs | built with PIE, RELRO, stack protector, FORTIFY |
| node service | own user without rights, sees no home or devices, may write only its own folder on `/data` |
| LEDs | off after the start, programs can switch them on |
| hang | hardware watchdog restarts the board after 30 s (60 s while starting) |

Known limits: no secure boot (the AM3358 on this board has no user keys), so someone with physical access can change the card.
The signing key lies unencrypted on the build PC. `sudo` of `admin` needs no password: the SSH key is the only lock.

## Layout

| | start | size | |
|---|---|---|---|
| U-Boot environment, 2 copies | 1 MiB / 1.5 MiB | 128 KiB each | which copy starts, tries left |
| p1 | 4 MiB | 32 MiB FAT | MLO, u-boot.img, boot.scr |
| p2, p3 | | 400 MiB each | system A, system B (kernel inside) |
| p4 | | 512 MiB | `/data` |
