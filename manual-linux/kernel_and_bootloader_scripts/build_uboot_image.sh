#!/usr/bin/env bash
# Build U-Boot (MLO, u-boot.img) for the BeagleBone Black.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../common.sh"

UBOOT_DIR="${UBOOT_DIR:-${BUILD_ROOT}/images/u-boot}"
BUILD_DIR="release"

[[ -d "${UBOOT_DIR}" ]] || die "U-Boot source directory not found: ${UBOOT_DIR} (run fetch_sources.sh uboot)"
find_cross

cd "${UBOOT_DIR}"

make ARCH=arm CROSS_COMPILE="${CROSS}" O="${BUILD_DIR}" distclean
make ARCH=arm CROSS_COMPILE="${CROSS}" O="${BUILD_DIR}" am335x_evm_defconfig
# make ARCH=arm CROSS_COMPILE="${CROSS}" O="${BUILD_DIR}" menuconfig
make ARCH=arm CROSS_COMPILE="${CROSS}" O="${BUILD_DIR}" -j"${JOBS}"

echo "Build complete. Output is in: ${UBOOT_DIR}/${BUILD_DIR}"
