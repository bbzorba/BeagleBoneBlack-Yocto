# U-Boot for "make emu": the same boot script, environment and disk layout as on the board, in QEMU's virtual ARM board
require recipes-bsp/u-boot/u-boot_2026.01.bb
FILESEXTRAPATHS:prepend := "${THISDIR}/files:${COREBASE}/meta/recipes-bsp/u-boot/files:"
SUMMARY = "U-Boot for the test in the emulator"
PROVIDES = "u-boot-emu"
SRC_URI += "file://bbb.cfg file://emu.cfg"
UBOOT_MACHINE = "qemu_arm_defconfig"
UBOOT_SUFFIX = "bin"
UBOOT_BINARY = "u-boot.bin"
SPL_BINARY = ""
UBOOT_ENV = ""
do_deploy() {
    install -D -m 0644 ${B}/u-boot.bin ${DEPLOYDIR}/u-boot-emu.bin
}
