#!/usr/bin/env bash
# Build the BeagleBoard 5.10 kernel (zImage, uImage, dtbs, modules) with the CAN overlay of this repository.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../common.sh"

KERNEL_DIR="${KERNEL_DIR:-${BUILD_ROOT}/images/bbb_cross_build}"
[[ -d "${KERNEL_DIR}" ]] || die "Kernel source directory not found: ${KERNEL_DIR} (run fetch_sources.sh kernel)"
find_cross

# uImage needs mkimage; the U-Boot build has one
export PATH="${PATH}:${BUILD_ROOT}/images/u-boot/release/tools"
command -v mkimage >/dev/null 2>&1 || die "mkimage not found: build U-Boot first or install u-boot-tools"

cd "${KERNEL_DIR}"

# CAN overlay (can0 on P9_24/P9_26)
cp "${REPO_DIR}/dts/BB-DCAN1-00A0.dts" arch/arm/boot/dts/overlays/
grep -q 'BB-DCAN1-00A0' arch/arm/boot/dts/overlays/Makefile ||
    sed -i '0,/\.dtbo/s//.dtbo\t\\\n\tBB-DCAN1-00A0.dtbo/' arch/arm/boot/dts/overlays/Makefile

make ARCH=arm CROSS_COMPILE="${CROSS}" distclean
make ARCH=arm CROSS_COMPILE="${CROSS}" bb.org_defconfig
#make ARCH=arm CROSS_COMPILE="${CROSS}" menuconfig
make ARCH=arm CROSS_COMPILE="${CROSS}" zImage uImage dtbs LOADADDR=0x80008000 -j"${JOBS}"
make ARCH=arm CROSS_COMPILE="${CROSS}" modules -j"${JOBS}"

# Modules go into the root file systems with the BusyBox scripts.
echo "Build complete. Output is in: ${KERNEL_DIR}"
