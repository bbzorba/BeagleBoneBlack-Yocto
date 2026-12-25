#!/usr/bin/env bash
# STATICALLY linked BusyBox root file system (small, stands alone as initramfs).
set -euo pipefail
export MODE=static
source "$(dirname "${BASH_SOURCE[0]}")/busybox_common.sh"

build_busybox_rootfs
install_modules
echo "Root file system: ${ROOTFS_DIR}"
