#!/usr/bin/env bash
# Buildroot image (U-Boot, kernel, root file system, sdcard.img) with OpenSSH, key login only.
#   keys/admin.pub  (or PUBKEY=<file>)          the SSH key that may log in as root, required
#   keys/root.hash  (or ROOT_HASH_FILE=<file>)  optional password hash for the serial console
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../common.sh"

SCRIPTS="${MANUAL_DIR}/buildroot_scripts"
BUILDROOT_DIR="${BUILDROOT_DIR:-${BUILD_ROOT}/buildroot-2025.02.13}"
export PUBKEY="${PUBKEY:-${KEYS}/admin.pub}"
export ROOT_HASH_FILE="${ROOT_HASH_FILE:-${KEYS}/root.hash}"

[[ -d "${BUILDROOT_DIR}" ]] || die "Buildroot directory not found: ${BUILDROOT_DIR} (run fetch_sources.sh buildroot)"
[[ -s "${PUBKEY}" ]] || die "SSH public key not found: ${PUBKEY}"
[[ -x "${ARM_TOOLCHAIN}/bin/arm-none-linux-gnueabihf-gcc" ]] ||
    die "toolchain not found: ${ARM_TOOLCHAIN} (run fetch_sources.sh toolchain)"

# Buildroot refuses a PATH with spaces; WSL adds the Windows folders ("Program Files") to it
PATH="$(printf '%s' "${PATH}" | tr ':' '\n' | grep -v '[[:space:]]' | paste -sd: -)"
export PATH

cd "${BUILDROOT_DIR}"

# our config is the .config; the placeholders get the paths of this checkout
sed -e "s|@TOOLCHAIN@|${ARM_TOOLCHAIN}|g" -e "s|@SCRIPTS@|${SCRIPTS}|g" "${SCRIPTS}/buildroot_custom.config" > .config
make olddefconfig

make -j"${JOBS}"
echo "Buildroot build complete! Output images are in ${BUILDROOT_DIR}/output/images/"
