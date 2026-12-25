#!/usr/bin/env bash
# Copy boot loader, kernel, initramfs and root file system to a prepared, mounted SD card:
#   p1 FAT (BOOT), p2 swap, p3 ext4 (rootfs). It does not partition or format anything.
# SD_BOOT_DIR, SD_ROOTFS_DIR, ROOTFS_MODE=static|dynamic can be set in the environment.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

KERNEL_IMAGE_DIR="${KERNEL_DIR:-${BUILD_ROOT}/images/bbb_cross_build}/arch/arm/boot"
UBOOT_BUILD_DIR="${BUILD_ROOT}/images/u-boot/release"
SD_BOOT_DIR="${SD_BOOT_DIR:-/media/${USER:-$(id -un)}/BOOT}"
SD_ROOTFS_DIR="${SD_ROOTFS_DIR:-/media/${USER:-$(id -un)}/rootfs}"
SUDO=""
[[ ${EUID} -eq 0 ]] || SUDO="sudo"

mountpoint -q "${SD_BOOT_DIR}" || die "SD card BOOT partition not mounted at: ${SD_BOOT_DIR}"
mountpoint -q "${SD_ROOTFS_DIR}" || die "SD card rootfs partition not mounted at: ${SD_ROOTFS_DIR}"
[[ -f "${KERNEL_IMAGE_DIR}/zImage" ]] || die "zImage not found, run build_BBB_kernel.sh first"

choice="${ROOTFS_MODE:-}"
[[ -n "${choice}" ]] || read -r -p "Select rootfs type (static/dynamic) [s/d]: " choice
case "${choice}" in
    s|S|static|STATIC) ROOTFS_NAME=static_rootfs ;;
    d|D|dynamic|DYNAMIC) ROOTFS_NAME=dynamic_rootfs ;;
    *) die "Invalid rootfs selection: ${choice} (use s|d or static|dynamic)" ;;
esac
ROOTFS_DIR="${BUILD_ROOT}/images/${ROOTFS_NAME}"
[[ -d "${ROOTFS_DIR}" ]] || die "Selected rootfs directory (${ROOTFS_DIR}) does not exist"

# root partition: the root file system with the kernel modules, owned by root
${SUDO} cp -a --no-preserve=ownership "${ROOTFS_DIR}/." "${SD_ROOTFS_DIR}/"

# boot partition (FAT has no owners, so no cp -a)
${SUDO} mkdir -p "${SD_BOOT_DIR}/payload" "${SD_BOOT_DIR}/extlinux"
${SUDO} cp "${KERNEL_IMAGE_DIR}/zImage" "${KERNEL_IMAGE_DIR}/dts/am335x-boneblack.dtb" "${SD_BOOT_DIR}/payload/"
${SUDO} cp "${MANUAL_DIR}/extlinux/extlinux.conf" "${SD_BOOT_DIR}/extlinux/"

echo "Creating initramfs from ${ROOTFS_NAME} (without kernel modules)..."
(cd "${ROOTFS_DIR}" && find . -path './lib/modules' -prune -o -print | cpio -H newc -o -R 0:0) |
    gzip -9 | ${SUDO} tee "${SD_BOOT_DIR}/payload/initramfs" >/dev/null

if [[ -f "${UBOOT_BUILD_DIR}/MLO" ]]; then
    ${SUDO} cp "${UBOOT_BUILD_DIR}/MLO" "${UBOOT_BUILD_DIR}/u-boot.img" "${UBOOT_BUILD_DIR}/spl/u-boot-spl.bin" "${SD_BOOT_DIR}/"
else
    echo "WARNING: no U-Boot build in ${UBOOT_BUILD_DIR}, boot loader not copied."
fi
sync
echo "All files copied to the SD card."
