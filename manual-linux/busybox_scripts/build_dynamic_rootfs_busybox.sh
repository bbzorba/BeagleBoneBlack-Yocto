#!/usr/bin/env bash
# DYNAMICALLY linked BusyBox root file system with the ARM C library, to test normal ARM programs:
#   arm-linux-gnueabihf-gcc -o hello hello.c && cp hello <rootfs>/usr/bin/
# On the board: readelf -d is not there; check the needed libraries on the PC with
#   arm-linux-gnueabihf-readelf -d hello | grep NEEDED
set -euo pipefail
export MODE=dynamic
source "$(dirname "${BASH_SOURCE[0]}")/busybox_common.sh"

# the run-time libraries of the cross compiler
LIBC="$("${CROSS}gcc" -print-file-name=libc.so.6)"
[[ "${LIBC}" == /* && -f "${LIBC}" ]] || die "libc.so.6 of ${CROSS}gcc not found"
SYSROOT_LIB="${SYSROOT_LIB:-$(dirname "$(realpath -s "${LIBC}")")}"

build_busybox_rootfs

echo "--- Copying ARM shared libraries from ${SYSROOT_LIB} ---"
mkdir -p "${ROOTFS_DIR}/lib"
cp -a "${SYSROOT_LIB}"/*.so* "${ROOTFS_DIR}/lib/"

install_modules
echo "Root file system: ${ROOTFS_DIR}"
