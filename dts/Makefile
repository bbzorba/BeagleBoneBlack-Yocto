# Build the device tree overlays. KSRC is the kernel source the board runs:
#   make KSRC=/path/to/linux
KSRC ?= ../../build-manual/images/bbb_cross_build
BUILD ?= build
CPP ?= cpp
DTC ?= dtc

.PHONY: all clean
all: $(BUILD)/BB-DCAN1-00A0.dtbo

$(BUILD)/%.dtbo: %.dts
	@mkdir -p $(BUILD)
	$(CPP) -nostdinc -undef -D__DTS__ -x assembler-with-cpp -I $(KSRC)/include $< > $(BUILD)/$*.pre.dts
	$(DTC) -@ -I dts -O dtb -o $@ $(BUILD)/$*.pre.dts

clean:
	rm -rf $(BUILD)
