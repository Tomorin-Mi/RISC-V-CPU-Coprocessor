# Makes the assembly into a format we can use.
include ../../toolchain.mk

CC := $(RISCV_PREFIX)gcc
AS := $(RISCV_PREFIX)as
LD := $(RISCV_PREFIX)ld
OBJCOPY := $(RISCV_PREFIX)objcopy
# Since all the data in this program is defined as a constant, -O0 is mandatory here, else it simply pre-calculates the value to
# write to the 7-segment registers at compile time, ironically not requiring any of the extra facilities we have on the processor.
CFLAGS := -Wall -Wpedantic -Wextra -Werror -std=c11 -O0 -march=rv32i -mabi=ilp32 -ffreestanding -nostdlib -fno-pie -fno-pic -fno-stack-protector
# -mno-relax is here to stop AS from 'relaxing' control flow instructions, which means
# it won't replace a branch with a jump if it thinks it can get away with it.
ASFLAGS := -march=rv32i -mabi=ilp32 -mno-relax
LDFLAGS := -m elf32lriscv -T boot.ld
SRCS := $(wildcard *.c)
OBJS := $(patsubst %.c, %.o, $(SRCS))

.PHONY: clean all

all: boot.bin data.bin

boot.o: boot.S
	$(AS) $(ASFLAGS) -o "$@" "$<"

%.o: %.c
	$(CC) $(CFLAGS) -c $< -o $@

boot: $(OBJS) boot.o boot.ld
	$(LD) $(LDFLAGS) -o $@ $(OBJS) boot.o

boot.bin: boot
	$(OBJCOPY) -O binary -j .text.start -j .text $< $@

data.bin: boot
	$(OBJCOPY) -O binary -j .data -j .bss $< $@

clean:
	rm -f boot boot.bin data.bin *.o
