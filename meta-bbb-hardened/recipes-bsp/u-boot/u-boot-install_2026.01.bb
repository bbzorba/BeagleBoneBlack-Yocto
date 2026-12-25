# U-Boot for the first installation over Ethernet: sent over the serial line, runs from RAM only and is never written to
# the card. It accepts data over the network (fastboot), which the installed U-Boot does not.
require recipes-bsp/u-boot/u-boot_2026.01.bb
FILESEXTRAPATHS:prepend := "${THISDIR}/files:${COREBASE}/meta/recipes-bsp/u-boot/files:"
SUMMARY = "U-Boot for the first installation"
PROVIDES = "u-boot-install"
SRC_URI += "file://install.cfg"
UBOOT_SUFFIX = "bin"
UBOOT_BINARY = "u-boot.bin"
SPL_BINARY = ""
UBOOT_ENV = ""
# Packed as a kernel image: "bootm" of the old U-Boot then switches the caches off before it jumps ("go" does not)
do_deploy() {
    base=$(sed -n 's/^CONFIG_TEXT_BASE=//p' ${B}/.config)
    install -d ${DEPLOYDIR}
    ${B}/tools/mkimage -A arm -O linux -T kernel -C none -a $base -e $base -n "BBB installer" -d ${B}/u-boot.bin ${DEPLOYDIR}/u-boot-install.uimg
}
