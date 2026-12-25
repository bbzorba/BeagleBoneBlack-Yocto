# shellcheck shell=bash
# Shared part of the two BusyBox root file system scripts. Source it with MODE=static or MODE=dynamic.
# Root has no password unless ROOT_HASH_FILE (default keys/root.hash) holds one:
#   openssl passwd -6 > keys/root.hash
source "$(dirname "${BASH_SOURCE[0]}")/../common.sh"

BUSYBOX_DIR="${BUSYBOX_DIR:-${BUILD_ROOT}/busybox-1.37.0}"
ROOTFS_DIR="${BUILD_ROOT}/images/${MODE}_rootfs"
OBJ_DIR="${BUILD_ROOT}/images/busybox-${MODE}-obj"
KERNEL_DIR="${KERNEL_DIR:-${BUILD_ROOT}/images/bbb_cross_build}"
OVERLAY_DIR="${MANUAL_DIR}/busybox_scripts/rootfs_overlay"
ROOT_HASH_FILE="${ROOT_HASH_FILE:-${KEYS}/root.hash}"

[[ -d "${BUSYBOX_DIR}" ]] || die "BusyBox source directory not found: ${BUSYBOX_DIR} (run fetch_sources.sh busybox)"
find_cross

bb_make() { make -C "${BUSYBOX_DIR}" O="${OBJ_DIR}" ARCH=arm CROSS_COMPILE="${CROSS}" "$@"; }

build_busybox_rootfs() {
    mkdir -p "${OBJ_DIR}"
    bb_make defconfig

    # Off: features that do not cross-compile. On: shadow passwords for login.
    sed -i \
        -e 's/^CONFIG_SHA1_HWACCEL=.*/# CONFIG_SHA1_HWACCEL is not set/' \
        -e 's/^CONFIG_SHA256_HWACCEL=.*/# CONFIG_SHA256_HWACCEL is not set/' \
        -e 's/^CONFIG_TC=.*/# CONFIG_TC is not set/' \
        -e 's/^CONFIG_FEATURE_SUID=.*/# CONFIG_FEATURE_SUID is not set/' \
        -e 's/^# CONFIG_FEATURE_SHADOWPASSWDS is not set$/CONFIG_FEATURE_SHADOWPASSWDS=y/' \
        -e 's/^# CONFIG_USE_BB_SHADOW is not set$/CONFIG_USE_BB_SHADOW=y/' \
        "${OBJ_DIR}/.config"
    if [[ "${MODE}" == static ]]; then
        sed -i 's/^# CONFIG_STATIC is not set$/CONFIG_STATIC=y/' "${OBJ_DIR}/.config"
    else
        sed -i 's/^CONFIG_STATIC=.*$/# CONFIG_STATIC is not set/' "${OBJ_DIR}/.config"
    fi
    bb_make oldconfig < /dev/null

    bb_make -j"${JOBS}"
    rm -rf "${ROOTFS_DIR}"
    bb_make CONFIG_PREFIX="${ROOTFS_DIR}" install

    echo "--- Applying rootfs overlay ---"
    mkdir -p "${ROOTFS_DIR}"/{dev,proc,sys,root,tmp,var/log,var/run}
    chmod 1777 "${ROOTFS_DIR}/tmp"
    cp -a "${OVERLAY_DIR}/." "${ROOTFS_DIR}/"
    # the kernel starts /init of an initramfs
    ln -sf sbin/init "${ROOTFS_DIR}/init"

    local hash='*'
    if [[ -s "${ROOT_HASH_FILE}" ]]; then
        hash="$(head -n1 "${ROOT_HASH_FILE}")"
    else
        echo "No ${ROOT_HASH_FILE}: root gets no password, login on the serial console is not possible."
    fi
    printf 'root:%s:0:0:99999:7:::\n' "${hash}" > "${ROOTFS_DIR}/etc/shadow"
    chmod 600 "${ROOTFS_DIR}/etc/shadow"
}

install_modules() {
    if [[ -f "${KERNEL_DIR}/modules.order" ]]; then
        make -C "${KERNEL_DIR}" ARCH=arm CROSS_COMPILE="${CROSS}" INSTALL_MOD_PATH="${ROOTFS_DIR}" modules_install
    else
        echo "WARNING: no built kernel modules in ${KERNEL_DIR}, run build_BBB_kernel.sh and this script again."
    fi
}
