HOST_CC ?= cc
RISCV_PREFIX ?= riscv32-unknown-elf-
CC := $(RISCV_PREFIX)gcc
AS := $(RISCV_PREFIX)as
LD := $(RISCV_PREFIX)ld
OBJCOPY := $(RISCV_PREFIX)objcopy
OBJDUMP := $(RISCV_PREFIX)objdump
SIZE := $(RISCV_PREFIX)size

WARNINGS := -Wall -Wextra -Wpedantic -Werror
COMMON_CFLAGS := $(WARNINGS) -std=c11 -Os -march=rv32i -mabi=ilp32 \
                 -ffreestanding -nostdlib -fno-pie -fno-pic \
                 -fno-stack-protector -ffunction-sections -fdata-sections
ASFLAGS := -march=rv32i -mabi=ilp32 -mno-relax
LDFLAGS := -m elf32lriscv -T boot.ld --gc-sections

.PHONY: all host run-host clean

all: sensor_benchmark_cpu.bin sensor_benchmark_coproc.bin

host: sensor_benchmark_host_cpu sensor_benchmark_host_coproc

run-host: host
	./sensor_benchmark_host_cpu
	./sensor_benchmark_host_coproc

sensor_benchmark_host_cpu: main.c
	$(HOST_CC) $(WARNINGS) -std=c11 -O2 -DHOST_TEST=1 \
		-DUSE_COPROCESSOR=0 $< -o $@

sensor_benchmark_host_coproc: main.c
	$(HOST_CC) $(WARNINGS) -std=c11 -O2 -DHOST_TEST=1 \
		-DUSE_COPROCESSOR=1 $< -o $@

boot.o: boot.s
	$(AS) $(ASFLAGS) -o $@ $<

main_cpu.o: main.c
	$(CC) $(COMMON_CFLAGS) -DUSE_COPROCESSOR=0 -c $< -o $@

main_coproc.o: main.c
	$(CC) $(COMMON_CFLAGS) -DUSE_COPROCESSOR=1 -c $< -o $@

sensor_benchmark_cpu.elf: boot.o main_cpu.o boot.ld
	$(LD) $(LDFLAGS) -o $@ boot.o main_cpu.o
	$(SIZE) $@

sensor_benchmark_coproc.elf: boot.o main_coproc.o boot.ld
	$(LD) $(LDFLAGS) -o $@ boot.o main_coproc.o
	$(SIZE) $@
	$(OBJDUMP) -d $@ > sensor_benchmark_coproc.disasm

sensor_benchmark_cpu.bin: sensor_benchmark_cpu.elf
	$(OBJCOPY) -O binary -j .text.start -j .text $< $@

sensor_benchmark_coproc.bin: sensor_benchmark_coproc.elf
	$(OBJCOPY) -O binary -j .text.start -j .text $< $@

clean:
	rm -f *.o *.elf *.bin *.disasm sensor_benchmark_host_cpu sensor_benchmark_host_coproc
