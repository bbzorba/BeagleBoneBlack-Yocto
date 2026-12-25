# shellcheck shell=bash
# Shared settings of the manual build scripts. Source it, do not run it.
# Everything can be changed from the environment: BUILD_ROOT, CROSS, JOBS, KEYS.
MANUAL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(dirname "${MANUAL_DIR}")"
# downloads, sources and outputs stay outside git
BUILD_ROOT="${BUILD_ROOT:-$(dirname "${REPO_DIR}")/build-manual}"
JOBS="${JOBS:-$(nproc)}"
KEYS="${KEYS:-${REPO_DIR}/keys}"
ARM_TOOLCHAIN="${ARM_TOOLCHAIN:-${BUILD_ROOT}/toolchain/arm-gnu-toolchain-14.2.rel1-x86_64-arm-none-linux-gnueabihf}"

die() { echo "ERROR: $*" >&2; exit 1; }

# pick a cross compiler if CROSS is not set
find_cross() {
    if [[ -z "${CROSS:-}" ]]; then
        local c
        for c in arm-linux-gnueabihf- arm-linux-gnueabi- "${ARM_TOOLCHAIN}/bin/arm-none-linux-gnueabihf-"; do
            if command -v "${c}gcc" >/dev/null 2>&1; then CROSS="$c"; break; fi
        done
    fi
    command -v "${CROSS:-none}gcc" >/dev/null 2>&1 || die "no ARM cross compiler found, set CROSS=<prefix>"
}
