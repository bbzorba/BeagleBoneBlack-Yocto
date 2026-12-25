SUMMARY = "Hardened minimal image for the BeagleBone Black"
LICENSE = "MIT"
inherit core-image extrausers
IMAGE_INSTALL = "packagegroup-core-boot openssh-sshd bbb-system bbb-node bbb-apps rauc libubootenv-bin kernel-image kernel-devicetree ${CORE_IMAGE_EXTRA_INSTALL}"
IMAGE_FEATURES = "read-only-rootfs"
IMAGE_LINGUAS = ""
# no loadable modules beyond what the image needs; nothing recommended that nobody asked for
NO_RECOMMENDATIONS = "1"
IMAGE_FSTYPES = "ext4 wic.zst wic.bmap"
WKS_FILE = "bbb-ab.wks"
IMAGE_BOOT_FILES = "u-boot.img MLO boot.scr"
IMAGE_ROOTFS_EXTRA_SPACE = "8192"
# root and admin have no password at all ("*"): the only way in is SSH with the key
EXTRA_USERS_PARAMS = "usermod -p '*' root; useradd -m -d /home/admin -s /bin/sh -p '*' admin;"
# :append = after the read-only step of OE-Core, which rewrites /etc/default/ssh
ROOTFS_POSTPROCESS_COMMAND:append = " bbb_finish"
bbb_finish() {
    echo bbb > ${IMAGE_ROOTFS}${sysconfdir}/hostname
    install -D -m 0644 ${BBB_KEYS}/admin.pub ${IMAGE_ROOTFS}${datadir}/bbb/authorized_keys
    printf 'SYSCONFDIR=/data/ssh\nSSHD_OPTS=""\n' > ${IMAGE_ROOTFS}${sysconfdir}/default/ssh
    # no login prompts on screen or serial line: nobody could log in there anyway
    ln -sf /dev/null ${IMAGE_ROOTFS}${sysconfdir}/systemd/system/getty.target
}
do_rootfs[file-checksums] += "${BBB_KEYS}/admin.pub:True"
