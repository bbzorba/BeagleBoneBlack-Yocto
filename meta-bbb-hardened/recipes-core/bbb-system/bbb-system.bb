SUMMARY = "Network, firewall, health check and updates of the hardened BeagleBone system"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COREBASE}/meta/COPYING.MIT;md5=3da9cfbcb788c80a0384361b4de20420"
SRC_URI = "file://90-slots.rules file://data.mount file://10-ethernet.network file://90-hardening.conf file://firewall.nft \
           file://firewall.service file://bbb-health file://bbb-health.service file://bbb-update \
           file://post-install file://sudo-admin file://watchdog.conf file://journal.conf file://need-data.conf \
           file://bbb-blocked file://bbb-blocked.service file://91-leds.rules file://resolved.conf file://bbb-tmpfiles.conf"
S = "${UNPACKDIR}"
inherit systemd
SYSTEMD_SERVICE:${PN} = "data.mount firewall.service bbb-health.service bbb-blocked.service"
# The image takes no recommendations, so everything needed is named here: network service, file system check, RAUC's
# settings and start confirmation, libseccomp (without it systemd ignores the SystemCallFilter of the services)
RDEPENDS:${PN} = "nftables systemd-networkd e2fsprogs-e2fsck os-release sudo rauc rauc-service rauc-mark-good rauc-conf libseccomp libacl systemd-extra-utils iproute2-ip"
do_configure[noexec] = "1"
do_compile[noexec] = "1"
do_install() {
    install -D -m 0644 90-slots.rules ${D}${nonarch_base_libdir}/udev/rules.d/90-slots.rules
    install -D -m 0644 91-leds.rules ${D}${nonarch_base_libdir}/udev/rules.d/91-leds.rules
    install -D -m 0644 10-ethernet.network ${D}${nonarch_libdir}/systemd/network/10-ethernet.network
    install -D -m 0644 90-hardening.conf ${D}${nonarch_libdir}/sysctl.d/90-hardening.conf
    install -D -m 0644 watchdog.conf ${D}${nonarch_libdir}/systemd/system.conf.d/watchdog.conf
    install -D -m 0644 journal.conf ${D}${nonarch_libdir}/systemd/journald.conf.d/50-bbb.conf
    install -D -m 0644 resolved.conf ${D}${nonarch_libdir}/systemd/resolved.conf.d/50-bbb.conf
    install -D -m 0644 bbb-tmpfiles.conf ${D}${nonarch_libdir}/tmpfiles.d/bbb.conf
    for f in data.mount firewall.service bbb-health.service bbb-blocked.service; do
        install -D -m 0644 $f ${D}${systemd_system_unitdir}/$f
    done
    install -D -m 0644 need-data.conf ${D}${systemd_system_unitdir}/sshdgenkeys.service.d/data.conf
    install -D -m 0644 need-data.conf ${D}${systemd_system_unitdir}/rauc.service.d/data.conf
    install -D -m 0644 firewall.nft ${D}${datadir}/bbb/firewall.nft
    install -D -m 0755 bbb-health ${D}${libexecdir}/bbb-health
    install -D -m 0755 post-install ${D}${libexecdir}/bbb-post-install
    install -D -m 0755 bbb-blocked ${D}${libexecdir}/bbb-blocked
    install -D -m 0755 bbb-update ${D}${sbindir}/bbb-update
    install -D -m 0440 sudo-admin ${D}${sysconfdir}/sudoers.d/admin
    install -d ${D}/data
}
FILES:${PN} += "${nonarch_base_libdir}/udev ${nonarch_libdir}/systemd ${nonarch_libdir}/sysctl.d ${nonarch_libdir}/tmpfiles.d ${systemd_system_unitdir} ${datadir}/bbb /data"
