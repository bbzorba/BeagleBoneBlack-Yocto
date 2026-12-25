SUMMARY = "Small example programs for the user LEDs of the BeagleBone Black"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COREBASE}/meta/COPYING.MIT;md5=3da9cfbcb788c80a0384361b4de20420"
# sources stay in apps/ at the top of the repository
FILESEXTRAPATHS:prepend := "${THISDIR}/../../../apps:"
SRC_URI = "file://Makefile file://common/bbb_led.h file://hello/main.c file://led-control/main.c file://led-blink/main.c"
S = "${UNPACKDIR}"
do_compile() {
    oe_runmake
}
do_install() {
    oe_runmake install DESTDIR=${D} PREFIX=${prefix}
}
