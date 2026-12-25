FILESEXTRAPATHS:prepend := "${THISDIR}/files:"
SRC_URI:append:beaglebone-yocto = " file://hardening.cfg file://bbb.cfg"
# the default "netfilter" feature is applied after bbb.cfg and would turn the firewall into modules, which the image has not
KERNEL_EXTRA_FEATURES = ""
SRC_URI:append:beaglebone-yocto = " file://leds.cfg"
