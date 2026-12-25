# Linux user programs for the BeagleBone Black.
#   make                                   build (CROSS_COMPILE=arm-linux-gnueabihf-)
#   make CROSS_COMPILE=                    build for this PC
#   make test                              tests on this PC, no board needed
#   make deploy BOARD=admin@192.168.7.2    copy to the board (SSH key login)
#   make run PROG=bbb-led-control ARGS="brightness 1" BOARD=...
CROSS_COMPILE ?= arm-linux-gnueabihf-
# keep the compiler of the environment (Yocto sets CC)
ifeq ($(origin CC),default)
CC := $(CROSS_COMPILE)gcc
endif
CFLAGS ?= -O2 -Wall -Wextra -Werror
CPPFLAGS += -Icommon
BUILD ?= build
PREFIX ?= /usr
BOARD ?= admin@192.168.7.2
# the admin user cannot write /sys, so run uses sudo
RUN_AS ?= sudo
DEPLOY_DIR ?= /tmp
SSH_OPTS ?=

PROGS := $(BUILD)/bbb-hello $(BUILD)/bbb-led-control $(BUILD)/bbb-led-blink

.PHONY: all test install deploy run clean
all: $(PROGS)

$(BUILD)/bbb-hello: hello/main.c
$(BUILD)/bbb-led-control: led-control/main.c common/bbb_led.h
$(BUILD)/bbb-led-blink: led-blink/main.c common/bbb_led.h

$(PROGS):
	@mkdir -p $(BUILD)
	$(CC) $(CPPFLAGS) $(CFLAGS) $< -o $@ $(LDFLAGS)

test:
	$(MAKE) BUILD=$(BUILD)/host CC=cc all
	sh tests/test_leds.sh $(BUILD)/host

install: all
	install -d $(DESTDIR)$(PREFIX)/bin
	install -m 0755 $(PROGS) $(DESTDIR)$(PREFIX)/bin/

deploy: all
	scp $(SSH_OPTS) $(PROGS) $(BOARD):$(DEPLOY_DIR)/

run: deploy
	ssh $(SSH_OPTS) $(BOARD) "$(RUN_AS) $(DEPLOY_DIR)/$(PROG) $(ARGS)"

clean:
	rm -rf $(BUILD)
