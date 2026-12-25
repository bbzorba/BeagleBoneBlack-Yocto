# Architecture

How this system is built, brought onto the board, started, updated and debugged, and how its parts talk to each other.
How to use it is in the [README](README.md).

The BeagleBone Black (TI AM3358, 512 MB RAM) runs Linux, so there is no single firmware with a main loop: several small programs and
settings of ours work together with U-Boot, the kernel, systemd and RAUC. Section 2 shows them as sequence diagrams.

## 1. Block diagram

```mermaid
flowchart LR
    subgraph PC["Build PC"]
        LAYER["meta-bbb-hardened<br/>recipes, settings, services"]
        BB["bitbake<br/>(tools/bb.sh)"]
        KEYS[("keys/<br/>never in git")]
        MK["make flash / ssh"]
    end
    subgraph SD["SD card"]
        P1["p1 boot<br/>MLO, u-boot.img, boot.scr"]
        ENV["U-Boot environment, 2 copies<br/>order and tries left"]
        PA["p2 system A"]
        PB["p3 system B"]
        DATA["p4 /data"]
    end
    subgraph RUN["BeagleBone Black, running system"]
        FW["firewall.nft"]
        SSHD["sshd<br/>key only"]
        UPD["bbb-update"]
        RAUC["RAUC"]
        HEALTH["bbb-health"]
        CNT["bbb-blocked"]
        NODE["bbb-node (C)"]
    end
    BROKER(["MQTT broker"])
    WEB["Live Lab website"]
    OTHER["other nodes: hub, bathroom"]

    LAYER --> BB
    KEYS --> BB
    BB -- "signed bundle" --> MK
    MK -- "SSH, Ethernet" --> SSHD --> UPD --> RAUC
    RAUC -- "writes the copy that is not running" --> PA & PB
    RAUC --> ENV
    HEALTH -- "good or bad" --> ENV
    HEALTH -- "update history" --> DATA
    FW -- "counter" --> CNT -- "/run/bbb/blocked" --> NODE
    NODE -- "24 h memory" --> DATA
    NODE <-- "MQTT over TLS, 8883" --> BROKER
    OTHER --> BROKER --> WEB
```

| Part | File | Job |
|---|---|---|
| Boot script | `recipes-bsp/u-boot/files/boot.cmd` | Chooses system A or B, counts the tries, starts the kernel |
| Data partition | `data.mount`, `90-slots.rules` | Same device names on card and emulator, mounts `/data` |
| Firewall | `firewall.nft`, `firewall.service` | Drops everything that is not allowed, counts access attempts |
| Network | `10-ethernet.network`, `90-hardening.conf` | Address by DHCP, IPv4 only, kernel network settings |
| Update | `bbb-update`, `post-install`, RAUC `system.conf` | Takes the bundle, installs it, notes "next start is a trial" |
| Health check | `bbb-health` | Keeps or rejects a new system, history of the updates, start time |
| Firewall counter | `bbb-blocked` | Only root may read the firewall: copies the number to a file |
| Node service | `recipes-core/bbb-node/files/bbb-node.c`, `day.h` | Reports to the MQTT broker, watches the other nodes |
| Example programs | `apps/`, `recipes-apps/bbb-apps/bbb-apps.bb` | LEDs through `/sys/class/leds`; started by hand, nothing depends on them |
| Image | `recipes-core/images/bbb-image.bb` | Package list, users without passwords, read-only root |

The unit files and scripts lie in `meta-bbb-hardened/recipes-core/bbb-system/files/` unless another path is given.

## 2. How our code talks to each other

### Start

```mermaid
sequenceDiagram
    participant U as U-Boot + boot.cmd
    participant E as U-Boot environment
    participant S as systemd
    participant F as firewall.service
    participant H as bbb-health
    participant B as bbb-blocked
    participant N as bbb-node
    participant Q as MQTT broker
    U->>E: read BOOT_ORDER and tries left
    U->>E: one try less for the chosen system
    U->>S: kernel with root=PARTUUID, rauc.slot=A or B
    S->>S: mount /data
    S->>F: load firewall.nft
    Note over S,F: the network needs the firewall, no firewall means no network
    S->>S: networkd (DHCP), sshd.socket
    S->>H: start
    H->>H: SSH on? After an update also: address there?
    H->>S: exit 0, writes /run/bbb/boot_s
    S->>E: boot-complete.target, rauc-mark-good: 3 tries again
    S->>B: start
    loop every 60 s
        B->>B: nft counter to /run/bbb/blocked
    end
    S->>N: start after network and time are there
    N->>Q: TLS, last will "offline", status "online"
```

### One minute of `bbb-node`

```mermaid
sequenceDiagram
    participant O as Hub, bathroom node
    participant Q as MQTT broker
    participant N as bbb-node
    participant F as files of the other services
    O->>Q: their state messages
    Q->>N: same messages (subscribed)
    N->>N: remember when each node was heard, is the plant node online?
    N->>F: read /run/bbb/blocked, /run/bbb/boot_s, /data/updates/count
    N->>N: write this minute into the 24 h ring (day.h)
    opt every 15 minutes
        N->>F: save the ring to /data/node/day.bin
    end
    N->>Q: study_room/state (QoS 1, retained)
    Q-->>N: confirmation, its delay is the broker's answer time (median of 1 h)
    alt connection lost
        N->>N: wait 5 s, doubled up to 300 s
        N->>Q: connect again, publish at once
    end
```

- A minute without the broker counts as an outage and not against the other nodes. The board is wired, so an outage is the
  internet connection or the broker, not the Wi-Fi.
- A node counts as offline when it is silent for longer than its normal gap (hub 150 s, bathroom node twice its period plus 60 s).
  The plant node has no connection of its own: the hub says whether it hears it.
- Nothing is recorded before the clock is set. The broker is public, so everything received is treated as untrusted and the messages
  hold no names, addresses or keys.
- Message: `sys` (slot, CPU, memory, data partition, Ethernet speed, start time), `net` (answer time, outage minutes, minutes seen),
  `up` (hub, living room, bathroom in %), `sec` (blocked attempts), `upd` (updates that stayed and that were taken back).

### Update and way back

```mermaid
sequenceDiagram
    participant P as PC: make flash
    participant U as bbb-update
    participant R as RAUC
    participant I as post-install
    participant B as U-Boot + boot.cmd
    participant H as bbb-health (new system)
    P->>U: signed bundle over SSH
    U->>R: rauc install
    R->>R: check the signature, then write the other copy (dm-verity)
    R->>B: other copy first in BOOT_ORDER, 3 tries
    R->>I: installed
    I->>I: /data/rauc/update-pending = running slot
    U->>B: restart
    B->>H: start the new system, one try less
    alt address and SSH within 2 minutes
        H->>H: history: stayed + 1
        H->>B: marked good, 3 tries
    else no network or no SSH
        H->>H: history: taken back + 1
        H->>B: marked bad, restart into the old system
    else new system hangs or the kernel is broken
        B->>B: watchdog reset, after 3 tries the old system
        B->>H: old system finds its own slot in update-pending
        H->>H: history: taken back + 1
    end
```

## 3. Build

```mermaid
flowchart LR
    F["make fetch<br/>pinned sources"] --> B["make build<br/>bitbake"]
    K["make keys<br/>signing key, SSH key"] --> B
    L["meta-bbb-hardened"] --> B
    B --> UB["MLO, u-boot.img<br/>boot.scr"]
    B --> KR["zImage, device tree"]
    B --> RF["root file system (ext4)<br/>kernel inside /boot"]
    UB --> W["SD card image (wic)"]
    KR --> RF
    RF --> W
    RF --> RA["update bundle (.raucb)<br/>signed"]
    B --> UE["u-boot-emu.bin"]
    B --> UI["u-boot-install.uimg"]
```

- `tools/fetch.sh` checks out exact commits of OpenEmbedded-Core, bitbake, meta-yocto, meta-openembedded and meta-rauc.
- `conf/local.conf` sets `MACHINE = beaglebone-yocto` and `DISTRO = bbb-hardened`. The distro file holds the version number
  (`DISTRO_VERSION`): raise it before each update, the node reports it.
- Kernel: `linux-yocto` with the fragments `bbb.cfg` (what the board needs, all built in, no modules) and `hardening.cfg`.
- Three U-Boot builds: the one on the card, one for the emulator, and the installer that is only started from RAM.
- Output: `build/tmp/deploy/images/beaglebone-yocto/`.

## 4. Flash

| Way | When | Path |
|---|---|---|
| `make flash` | every update | SSH over Ethernet, signed bundle, into the copy that is not running |
| Card reader | first start or rescue | `make sdcard`, write `build/bbb-sdcard.img` to the card |
| `tools/install.py` | first start without a card reader | serial line starts the installer U-Boot in RAM, image over Ethernet (fastboot over UDP) |

Way without a card reader, in detail:

1. In the prompt of any U-Boot on the board: `loady 0x82000000`, then send `u-boot-install.uimg` with YMODEM (`tools/ypack.py` packs it,
   `tools/console-bridge.ps1` sends it), then `bootm 0x82000000 - ${fdtcontroladdr}`.
2. The installer U-Boot gets an address (`dhcp`) and waits for data (`fastboot udp`). Through the network it accepts data into RAM only.
3. `tools/install.py` sends 64 MiB blocks, compares CRC-32 in RAM, writes with `mmc write` over the serial console, reads back and
   compares again.

U-Boot on the card has no network update on purpose: at that stage nothing could check who is sending.

## 5. What happens at power-on

```mermaid
flowchart TD
    ROM["Boot ROM of the AM3358<br/>order: eMMC, then SD card (S2 held: SD first)"] --> MLO["MLO = U-Boot SPL from p1<br/>runs in on-chip RAM, sets up clocks and DDR"]
    MLO --> UB["u-boot.img from p1<br/>watchdog 60 s"]
    UB --> SCR["boot.scr from p1<br/>(compiled boot.cmd)"]
    SCR --> Q{"system with tries left?"}
    Q -- "no" --> RST["3 tries for both, reset"]
    Q -- "yes" --> K["zImage + am335x-boneblack.dtb<br/>from /boot of p2 (A) or p3 (B)"]
    K --> KOK{"loaded and started?"}
    KOK -- "no" --> RST2["reset, next try"]
    KOK -- "yes" --> L["Linux 6.18: root read-only<br/>panic restarts after 10 s"]
    L --> SD["systemd: watchdog 30 s<br/>mounts /data"]
    SD --> FW["firewall, then network and SSH"]
    FW --> HE["bbb-health"]
    HE --> G["system marked good"]
    G --> N["bbb-node reports online"]
```

1. **Boot ROM** (in the chip, cannot be changed) looks for a first-stage loader. It takes the eMMC before the SD card, unless S2 is
   held at power-on or the eMMC has no loader.
2. **MLO** is small enough for the on-chip RAM. Its main job is to start the DDR memory and load the full U-Boot.
3. **U-Boot** waits 1 s for a key on the serial console, then runs `boot.scr`.
4. **boot.scr** takes the first system in `BOOT_ORDER` that has a try left, stores one try less, and hands the kernel its root
   partition (by PARTUUID) and `rauc.slot=A` or `B`. Without any try left it gives both systems 3 tries and starts again.
5. **Kernel** mounts the root partition read-only and starts systemd.
6. **systemd** keeps the hardware watchdog fed. From here on the first diagram in section 2 applies.

## 6. Storage

| Place | Content | Changed by |
|---|---|---|
| 1 MiB and 1.5 MiB, 128 KiB each | U-Boot environment, two copies with checksum | `boot.cmd`, RAUC, `fw_setenv` |
| p1, 32 MiB FAT | `MLO`, `u-boot.img`, `boot.scr` | only a new card image; updates do not touch it |
| p2 / p3, 400 MiB ext4 | system A / B with kernel | RAUC |
| p4, 512 MiB ext4, `/data` | SSH host key, RAUC state, update history, 24 h memory of `bbb-node` | the services |
| RAM (`/run`, `/var`, journal) | everything else, gone after a restart | |

## 7. Debug

| What | How |
|---|---|
| Shell | `make ssh`; `sudo` works without a password |
| State | `make status`: slots, load, memory |
| Services | `systemctl --failed`, `journalctl -b -u bbb-node -u bbb-health`. The journal lies in RAM and covers this start only |
| Start time | `systemd-analyze blame` |
| Firewall | `sudo nft list ruleset` |
| Boot variables | `sudo fw_printenv \| grep BOOT_` |
| Serial console | 6-pin header J1, 3.3 V, 115200 8N1: MLO, U-Boot, kernel and systemd messages. No login there. Any key within 1 s stops U-Boot |
| Without the board | `make emu`: the same image, boot script and update path in QEMU; console output in `build/emu/console.log` |
| Logic of the 24 h memory | `make test` (also the example programs) |

| Sign | Likely cause |
|---|---|
| Old Linux starts instead of this one | the eMMC still has a loader: hold S2 at power-on, or see the README |
| Board restarts three times after an update | the new system hangs; it goes back by itself after about 4.5 minutes |
| No answer on the network, serial console fine | firewall did not load (then the network stays off on purpose) or no DHCP |
| `rauc install` refuses a bundle | signed with other keys than those built into the running system |
| New system unusable and the old one too | write the card again; `/data` is lost then |

Not possible here: secure boot. The AM3358 on this board has no user keys, so the ROM starts any `MLO`.

## 8. The classic way (`manual-linux/`)

Separate from the Yocto system: the same board, every part built by its own script. No A/B copies, no signed updates.

```mermaid
flowchart LR
    F["fetch_sources.sh"] --> U["build_uboot_image.sh<br/>MLO, u-boot.img 2025.01"]
    F --> K["build_BBB_kernel.sh<br/>zImage, dtb, modules 5.10"]
    F --> R["build_static / dynamic<br/>_rootfs_busybox.sh"]
    F --> B["build_linux_buildroot.sh<br/>own U-Boot, kernel, sdcard.img"]
    D["dts/<br/>CAN overlay"] --> K
    K -- "modules" --> R
    U --> C["copy_all_bins_to_sd.sh<br/>p1 BOOT, p3 rootfs"]
    K --> C
    R --> C
```

```mermaid
sequenceDiagram
    participant U as U-Boot
    participant K as Kernel 5.10
    participant I as BusyBox init
    participant S as rcS and S?? scripts
    U->>U: read extlinux.conf on p1
    U->>K: zImage, device tree, initramfs
    K->>I: /init
    I->>S: rcS mounts proc, sys, dev and p3 (read-only, for the modules)
    S->>S: S01logging, S02module (g_ether), S40network (eth0 fixed, usb0 DHCP)
    I->>I: login on ttyS0
```
