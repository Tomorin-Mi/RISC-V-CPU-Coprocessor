# Makes the assembly into a format we can use.
include ../../toolchain.mk

AS := $(RISCV_PREFIX)as
LD := $(RISCV_PREFIX)ld
OBJCOPY := $(RISCV_PREFIX)objcopy
ASFLAGS := -march=rv32i -mabi=ilp32 -mno-relax
LDFLAGS := -m elf32lriscv -T boot.ld
SRCS := $(wildcard *.S)
OBJS := $(patsubst %.S, %.o, $(SRCS))

.PHONY: clean all

all: boot.bin

%.o: %.S
	$(AS) $(ASFLAGS) -o "$@" "$<"

boot: $(OBJS) boot.ld
	$(LD) $(LDFLAGS) -o $@ $(OBJS)

boot.bin: boot
	$(OBJCOPY) -O binary $< $@

clean:
	rm -f boot boot.bin boot.o
