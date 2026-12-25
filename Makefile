# BeagleBone Black, hardened Yocto system. Run as a normal user, not as root (bitbake refuses root).
#   make keys     once: update-signing keys and SSH key into keys/ (never commit, back them up)
#   make fetch    get the pinned Yocto sources
#   make build    image for the SD card + signed update
#   make emu      test start, update and going back in the emulator
#   make flash    send the update to the board over Ethernet (BOARD=address)
#   make ssh      open a shell on the board
#   make test     tests of our programs on the PC, no board needed
-include local.mk
BOARD  ?= bbb.fritz.box
DEPLOY := build/tmp/deploy/images/beaglebone-yocto
KEYS   := keys
SSH    := ssh -i $(KEYS)/admin -o IdentitiesOnly=yes -o UserKnownHostsFile=$(KEYS)/known_hosts -o StrictHostKeyChecking=accept-new admin@$(BOARD)

.PHONY: keys fetch build sdcard emu flash ssh status test
keys:
	tools/make-keys.sh
fetch:
	tools/fetch.sh
build:
	tools/bb.sh bbb-bundle u-boot-emu u-boot-install
sdcard: build
	zstd -qdf $(DEPLOY)/bbb-image-beaglebone-yocto.rootfs.wic.zst -o build/bbb-sdcard.img
	@ls -lh build/bbb-sdcard.img
emu:
	tools/bb.sh qemu-system-native
	QEMU=$(CURDIR)/build/tmp/sysroots-components/x86_64/qemu-system-native/usr/bin/qemu-system-arm python3 tools/emu_test.py $(DEPLOY) $(KEYS) build/emu
flash:
	$(SSH) sudo bbb-update < $(DEPLOY)/bbb-bundle-beaglebone-yocto.raucb
status:
	$(SSH) 'sudo rauc status; uptime; free -m'
ssh:
	$(SSH)
test:
	$(MAKE) -C apps test
	mkdir -p build
	cc -Wall -Wextra -Werror -o build/test_day meta-bbb-hardened/recipes-core/bbb-node/files/test_day.c && build/test_day
