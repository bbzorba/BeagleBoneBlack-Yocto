#!/usr/bin/env bash
# Download the sources of the manual builds into BUILD_ROOT and check them.
#   fetch_sources.sh [toolchain] [busybox] [buildroot] [uboot] [kernel]     (default: all)
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

TC=arm-gnu-toolchain-14.2.rel1-x86_64-arm-none-linux-gnueabihf
KERNEL_TAG=5.10.168-ti-r83

get() { # url sha256
    local f="${BUILD_ROOT}/dl/${1##*/}"
    [[ -f "$f" ]] || curl -sSfL -o "$f" "$1"
    echo "$2  $f" | sha256sum -c -
}

mkdir -p "${BUILD_ROOT}/dl" "${BUILD_ROOT}/toolchain" "${BUILD_ROOT}/images"
[[ $# -gt 0 ]] || set -- toolchain busybox buildroot uboot kernel
for what in "$@"; do
    case "$what" in
    toolchain)
        get "https://developer.arm.com/-/media/Files/downloads/gnu/14.2.rel1/binrel/${TC}.tar.xz" \
            32301a5a33aab47810837cdab848a5a513ca22804d3168d3ada5833828b07912
        [[ -d "${ARM_TOOLCHAIN}" ]] || tar -xf "${BUILD_ROOT}/dl/${TC}.tar.xz" -C "${BUILD_ROOT}/toolchain" ;;
    busybox)
        get https://busybox.net/downloads/busybox-1.37.0.tar.bz2 \
            3311dff32e746499f4df0d5df04d7eb396382d7e108bb9250e7b519b837043a4
        [[ -d "${BUILD_ROOT}/busybox-1.37.0" ]] || tar -xf "${BUILD_ROOT}/dl/busybox-1.37.0.tar.bz2" -C "${BUILD_ROOT}" ;;
    buildroot)
        get https://buildroot.org/downloads/buildroot-2025.02.13.tar.gz \
            fb3810206a96656148799485cf7fd9cc1f44dec5a4c2018c1d19f88e6e21fd3f
        [[ -d "${BUILD_ROOT}/buildroot-2025.02.13" ]] || tar -xf "${BUILD_ROOT}/dl/buildroot-2025.02.13.tar.gz" -C "${BUILD_ROOT}" ;;
    uboot)
        [[ -d "${BUILD_ROOT}/images/u-boot" ]] ||
            git clone --depth 1 --branch v2025.01 https://github.com/u-boot/u-boot.git "${BUILD_ROOT}/images/u-boot"
        [[ "$(git -C "${BUILD_ROOT}/images/u-boot" rev-parse HEAD)" == 6d41f0a39d6423c8e57e92ebbe9f8c0333a63f72 ]] ||
            die "U-Boot is not the v2025.01 commit" ;;
    kernel)
        [[ -d "${BUILD_ROOT}/images/bbb_cross_build" ]] ||
            git clone --depth 1 --branch "${KERNEL_TAG}" https://github.com/beagleboard/linux.git \
                "${BUILD_ROOT}/images/bbb_cross_build"
        [[ "$(git -C "${BUILD_ROOT}/images/bbb_cross_build" rev-parse HEAD)" == c8de4d255b522439fc313f73b2d9dcc5b315357a ]] ||
            die "kernel is not the ${KERNEL_TAG} commit" ;;
    *) die "unknown source: $what" ;;
    esac
done
