# Manual Linux for the BeagleBone Black (without Yocto)

The classic way, one part at a time: U-Boot, kernel 5.10, BusyBox or Buildroot root file system, SD card.
Sources and outputs go to `../build-manual` next to the repository (`BUILD_ROOT` changes it).

```bash
./fetch_sources.sh                                        # toolchain, BusyBox, Buildroot, U-Boot, kernel
kernel_and_bootloader_scripts/build_uboot_image.sh        # MLO, u-boot.img
kernel_and_bootloader_scripts/build_BBB_kernel.sh         # zImage, uImage, dtbs, modules
busybox_scripts/build_static_rootfs_busybox.sh            # or build_dynamic_rootfs_busybox.sh
./copy_all_bins_to_sd.sh                                  # to a mounted card: p1 FAT BOOT, p2 swap, p3 ext4 rootfs
buildroot_scripts/build_linux_buildroot.sh                # independent: complete sdcard.img
```

Needed on the PC: `gcc-arm-linux-gnueabihf` (or set `CROSS=`), `build-essential bc bison flex libssl-dev libncurses-dev
swig python3-dev libgnutls28-dev uuid-dev cpio rsync unzip`.

## Login

There are no default passwords.

| system | serial console | network |
|---|---|---|
| BusyBox | only with `keys/root.hash` (`openssl passwd -6 > keys/root.hash`) | no SSH server |
| Buildroot | only with `keys/root.hash` | SSH as `root` with the key of `keys/admin.pub` |

`keys/` is at the top of the repository and ignored by git.

## Network

| link | board | PC |
|---|---|---|
| Ethernet `eth0` | 192.168.7.2 | 192.168.7.1: `networking_scripts/set_host_IP_address.sh <interface>` |
| USB `usb0` (g_ether) | DHCP | `networking_scripts/setup_usb_internet_sharing.sh`, once (NetworkManager) |

The g_ether MAC addresses are examples (`02:00:00:00:07:01` PC, `..:02` board); change them in `/etc/default/g_ether`
on the board and with `HOST_MAC=` on the PC.

## Boot files

`extlinux/extlinux.conf` is what `copy_all_bins_to_sd.sh` uses. `uEnv/` has other ways to boot, for U-Boot versions that
read `uEnv.txt`: `uEnv.txt` (card), `uEnv_tftp.txt` (TFTP), `uEnv_multiboot.txt` (eMMC, card, TFTP, NFS in turn).

## Tested on the board

2026-12-25, everything started from RAM (nothing written to card or eMMC): U-Boot 2025.01, kernel 5.10.168, BusyBox static and
dynamic, Buildroot 2025.02 (SSH with the key works, without it is refused), Ethernet, `g_ether` loads, LEDs, `can0` with the overlay.
A card written by `copy_all_bins_to_sd.sh` was only started in QEMU. TFTP and NFS start are not tested.
