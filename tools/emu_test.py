#!/usr/bin/env python3
"""Tests the image in QEMU's virtual ARM board with the same boot script, disk layout and update path as on the BeagleBone.

usage: emu_test.py <deploy dir> <keys dir> <work dir>
Not covered: the board's own first boot stage (MLO), its device tree, Ethernet chip and watchdog.
"""
import json, os, re, shutil, socket, subprocess, sys, time

deploy, keys, work = (os.path.abspath(p) for p in sys.argv[1:4])
PORT, M = 2222, "beaglebone-yocto"
os.makedirs(work, exist_ok=True)
disk, log = f"{work}/sd.img", f"{work}/console.log"
fails = []


def sh(*a, **k):
    return subprocess.run(a, capture_output=True, text=True, **k)


def ssh(cmd, user="admin", key="admin", stdin=None, timeout=300):
    return subprocess.run(["ssh", "-p", str(PORT), "-i", f"{keys}/{key}", "-o", "IdentitiesOnly=yes", "-o", "BatchMode=yes",
                           "-o", "StrictHostKeyChecking=accept-new", "-o", f"UserKnownHostsFile={work}/known_hosts",
                           "-o", "ConnectTimeout=5", f"{user}@127.0.0.1", cmd], stdin=stdin, capture_output=True, text=True, timeout=timeout)


def check(name, ok, info=""):
    print(("PASS " if ok else "FAIL ") + name + (f"  [{info}]" if info else ""), flush=True)
    if not ok:
        fails.append(name)


def wait_up(limit=240):
    """waits for a system that answers over SSH and has finished its start; returns the slot letter"""
    end = time.time() + limit
    while time.time() < end:
        try:
            r = ssh("sudo systemctl is-system-running --wait; cat /proc/cmdline", timeout=90)
            m = re.search(r"rauc\.slot=(\w)", r.stdout)
            if m:
                return m.group(1), r.stdout.split()[0]
        except subprocess.TimeoutExpired:
            pass
        time.sleep(3)
    return None, "no answer"


def boots():
    return open(log, errors="replace").read().count("Starting system ")


def update(path):
    with open(path, "rb") as f:
        return ssh("sudo bbb-update", stdin=f)


def report():
    """the node's last message from the public broker (the emulator has its own topic)"""
    r = sh("mosquitto_sub", "-h", "broker.hivemq.com", "-p", "8883", "--capath", "/etc/ssl/certs", "-t", "bbzorba/home-hub/v1/emu_test/state",
           "-R", "-C", "1", "-W", "75")
    return json.loads(r.stdout) if r.stdout.strip() else {}


def make_foreign():
    """a correct bundle, signed with a key the board does not know"""
    parts = os.path.join(deploy, "../../../sysroots-components/x86_64")
    env = dict(os.environ, PATH=f"{parts}/squashfs-tools-native/usr/bin:{parts}/squashfs-tools-native/usr/sbin:" + os.environ["PATH"],
               LD_LIBRARY_PATH=":".join(f"{parts}/{d}/usr/lib" for d in os.listdir(parts)))
    d, out = f"{work}/foreign", f"{work}/foreign.raucb"
    shutil.rmtree(d, ignore_errors=True)
    os.makedirs(d)
    if os.path.exists(out):
        os.remove(out)
    sh("openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", f"{work}/f.key", "-out", f"{work}/f.crt", "-days", "30", "-subj", "/CN=foreign")
    with open(f"{d}/rootfs.ext4", "wb") as f:
        f.write(os.urandom(1 << 20))
    with open(f"{d}/manifest.raucm", "w") as f:
        f.write("[update]\ncompatible=bbb-hardened\nversion=9\n[bundle]\nformat=verity\n[image.rootfs]\nfilename=rootfs.ext4\n")
    r = sh(f"{parts}/rauc-native/usr/bin/rauc", f"--cert={work}/f.crt", f"--key={work}/f.key", "bundle", d, out, env=env)
    if r.returncode:
        print(r.stderr)
    return out if r.returncode == 0 else None


def wait_boot(n, limit=300):
    end = time.time() + limit
    while boots() < n and time.time() < end:
        time.sleep(2)
    return boots() >= n


if os.path.exists(f"{work}/known_hosts"):
    os.remove(f"{work}/known_hosts")
subprocess.run(["zstd", "-qdf", f"{deploy}/bbb-image-{M}.rootfs.wic.zst", "-o", disk], check=True)
size = 1 << (os.path.getsize(disk) - 1).bit_length()          # an SD card's size must be a power of two
os.truncate(disk, size)
qemu = os.environ.get("QEMU", "qemu-system-arm")
vm = subprocess.Popen([qemu, "-machine", "virt,highmem=off", "-cpu", "cortex-a15", "-m", "512", "-nographic", "-monitor", "none",
                       "-bios", f"{deploy}/u-boot-emu.bin", "-device", "sdhci-pci", "-drive", f"file={disk},if=none,id=sd,format=raw",
                       "-device", "sd-card,drive=sd", "-netdev", f"user,id=n,hostfwd=tcp:127.0.0.1:{PORT}-:22,hostfwd=tcp:127.0.0.1:2223-:111",
                       "-device", "virtio-net-pci,netdev=n,romfile=", "-serial", f"file:{log}"], stdin=subprocess.DEVNULL,
                      env=dict(os.environ, LD_LIBRARY_PATH=os.path.join(deploy, "../../../sysroots-components/x86_64/libslirp-native/usr/lib")))
time.sleep(3)
if vm.poll() is not None:
    sys.exit("the emulator does not start")
try:
    slot, state = wait_up()
    check("first start from system A, SSH with the key works", slot == "A", state)
    if not slot:
        sys.exit(1)
    q = lambda c: ssh(c).stdout.strip()
    check("no failed service", state == "running", q("systemctl --failed --no-legend --plain"))
    check("system partition is read-only", "ro," in q("grep ' / ' /proc/mounts") + ",", q("grep ' / ' /proc/mounts"))
    check("root login refused", ssh("id", user="root").returncode != 0)
    r = sh("ssh", "-p", str(PORT), "-o", "PubkeyAuthentication=no", "-o", "StrictHostKeyChecking=no", "-o", "UserKnownHostsFile=/dev/null",
           "-o", "BatchMode=yes", "admin@127.0.0.1", "id")
    check("password login not offered", r.returncode != 0 and "password" not in r.stderr.split("(")[-1], r.stderr.strip().splitlines()[-1])
    ports = q("sudo cat /proc/net/tcp /proc/net/udp /proc/net/tcp6 /proc/net/udp6 2>/dev/null | awk '$4==\"0A\"||$4==\"07\"{print $2}'")
    check("only SSH and the DHCP client listen", {int(p.split(":")[1], 16) for p in ports.split() if not p.startswith(("3500007F", "3600007F"))} <= {22, 68}, ports.replace("\n", " "))
    fw = q("sudo nft list ruleset")
    check("firewall blocks everything else", "hook input priority filter; policy drop" in fw and "tcp dport 22" in fw)
    check("services are locked in (seccomp works)", "+SECCOMP" in q("systemctl --version") and q("ls /usr/lib/libseccomp.so.2") != "")
    rp = q("systemctl show -p MainPID --value bbb-node")
    check("node service runs without rights", "Seccomp:\t2" in q(f"sudo cat /proc/{rp}/status") and "CapEff:\t0000000000000000" in q(f"sudo cat /proc/{rp}/status"), q("systemctl is-active bbb-node"))
    check("example programs are installed", q("bbb-hello") == "Hello World!" and q("sudo env LED_BASE=/nowhere bbb-led-control brightness 1; echo $?").endswith("1"))
    check("no login prompt", q("systemctl list-units '*getty@*' --no-legend --plain") == "")
    check("passwords locked", q("sudo cut -d: -f2 /etc/shadow | grep -vc '^[*!]'") == "0")
    check("no /dev/mem", q("ls /dev/mem 2>/dev/null") == "")
    check("start confirmed by the health check", "BOOT_A_LEFT=3" in q("sudo fw_printenv"), q("sudo fw_printenv | grep BOOT_ | tr '\\n' ' '"))
    hostkey = q("sudo sha256sum /data/ssh/ssh_host_ed25519_key.pub")
    check("SSH host key lies on the data partition", len(hostkey) > 60)
    print("INFO " + q("free -m | sed -n 2p; df -h / | tail -1; systemd-analyze 2>/dev/null | head -1").replace("\n", " | "))

    # what the node reports: three knocks on a closed port must show up
    for _ in range(3):
        try:
            c = socket.create_connection(("127.0.0.1", 2223), 1)
            time.sleep(0.3)
            c.close()
        except OSError:
            pass
    time.sleep(65)
    check("blocked access attempts are counted", int(q("cat /run/bbb/blocked") or 0) > 0, q("cat /run/bbb/blocked"))
    j = report()
    print("INFO " + json.dumps(j))
    check("node reports over MQTT", j.get("sys", {}).get("slot") == "A" and j["sys"]["boot_s"] > 0 and j["net"]["win_min"] > 0 and j["net"]["broker_ms"] > 0)
    check("no failed start of the node service", q("systemctl show -p NRestarts --value bbb-node bbb-blocked").split() == ["0", "0"], q("journalctl -u bbb-node -o cat | tail -3"))

    n = boots()
    r = update(f"{deploy}/bbb-bundle-{M}.raucb")
    check("signed update accepted", r.returncode == 0, (r.stdout + r.stderr).strip().splitlines()[-1])
    check("board restarts by itself", wait_boot(n + 1))
    slot, state = wait_up()
    check("runs from system B after the update", slot == "B", state)
    check("update confirmed (no marker left)", q("ls /data/rauc/update-pending 2>/dev/null; sudo fw_printenv BOOT_B_LEFT") == "BOOT_B_LEFT=3")
    check("SSH host key survived the update", hostkey != "" and q("sudo sha256sum /data/ssh/ssh_host_ed25519_key.pub") == hostkey)

    bad = f"{work}/tampered.raucb"
    shutil.copyfile(f"{deploy}/bbb-bundle-{M}.raucb", bad)
    with open(bad, "r+b") as f:
        f.seek(5_000_000)
        b = f.read(64)
        f.seek(5_000_000)
        f.write(bytes(x ^ 0xFF for x in b))
    r = update(bad)
    check("changed update refused", r.returncode != 0, (r.stdout + r.stderr).strip().splitlines()[-1][:120])
    foreign = make_foreign()
    if not foreign:
        check("bundle with a foreign signature made", False)
    else:
        r = update(foreign)
        check("update with a foreign signature refused", r.returncode != 0, (r.stdout + r.stderr).strip().splitlines()[-1][:120])
    check("still running from B", wait_up()[0] == "B")

    # RAUC notices a changed file while it writes: the other system is unfinished then and must not be able to start
    env = q("sudo fw_printenv")
    check("unfinished system A is blocked", "BOOT_A_LEFT=0" in env or "BOOT_ORDER=B\n" in env + "\n", env and " ".join(x for x in env.split("\n") if x.startswith("BOOT_")))

    def install_and(change):
        """installs the good update into A, changes the new system, restarts"""
        with open(f"{deploy}/bbb-bundle-{M}.raucb", "rb") as f:
            r = ssh("sudo sh -c 'set -e; cat > /data/u.raucb; rauc install /data/u.raucb; rm /data/u.raucb; mkdir -p /run/t; mount /dev/slots/a /run/t; "
                    + change + "; umount /run/t; sync; systemctl --no-block reboot'", stdin=f)
        check("prepared: " + change, r.returncode == 0, r.stderr.strip()[-150:])

    # a new system that cannot start: destroy the kernel in A after the update
    n = boots()
    install_and("dd if=/dev/zero bs=4096 count=1 2>/dev/null 1<>/run/t/boot/zImage")
    check("broken system: 3 tries, then the old one", wait_boot(n + 4))
    slot, state = wait_up()
    check("back on system B without help", slot == "B", state)

    # a new system that starts but has no network
    n = boots()
    install_and("rm /run/t/usr/lib/systemd/network/10-ethernet.network")
    check("start of a system without network", wait_boot(n + 1))
    check("it gives up and restarts", wait_boot(n + 2, 400))
    slot, state = wait_up()
    check("back on system B after the failed health check", slot == "B", state)
    check("update history: 1 stayed, 2 rolled back", q("cat /data/updates/count") == "1 2", q("cat /data/updates/count"))
    j = report()
    check("the 24 h memory survives restarts", j.get("upd") == {"ok": 1, "back": 2} and j["net"]["win_min"] > 5, json.dumps(j.get("net")))
finally:
    vm.kill()
print(f"\n{'ALL PASSED' if not fails else 'FAILED: ' + ', '.join(fails)}")
sys.exit(bool(fails))
