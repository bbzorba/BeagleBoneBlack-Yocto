SUMMARY = "Study room node: reports to the MQTT broker and watches the other nodes"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COREBASE}/meta/COPYING.MIT;md5=3da9cfbcb788c80a0384361b4de20420"
SRC_URI = "file://bbb-node.c file://day.h file://bbb-node.service file://bbb-node.conf"
S = "${UNPACKDIR}"
DEPENDS = "mosquitto"
RDEPENDS:${PN} = "ca-certificates"
inherit systemd useradd pkgconfig
SYSTEMD_SERVICE:${PN} = "bbb-node.service"
USERADD_PACKAGES = "${PN}"
USERADD_PARAM:${PN} = "-r -u 950 -d /data/node -M -s /bin/false bbb-node"
do_compile() {
    ${CC} ${CPPFLAGS} ${CFLAGS} -std=gnu17 -Wall -Wextra -Werror -DFW='"${DISTRO_VERSION}"' -o bbb-node bbb-node.c ${LDFLAGS} -lmosquitto
}
do_install() {
    install -D -m 0755 bbb-node ${D}${libexecdir}/bbb-node
    install -D -m 0644 bbb-node.service ${D}${systemd_system_unitdir}/bbb-node.service
    install -D -m 0644 bbb-node.conf ${D}${nonarch_libdir}/tmpfiles.d/bbb-node.conf
}
FILES:${PN} += "${nonarch_libdir}/tmpfiles.d"
