# Select a GNU RISC-V toolchain. Both prefixes can emit RV32I/ILP32 code.
RISCV_PREFIX ?= $(shell \
	if command -v riscv32-unknown-elf-gcc >/dev/null 2>&1; then \
		printf '%s' 'riscv32-unknown-elf-'; \
	elif command -v riscv64-unknown-elf-gcc >/dev/null 2>&1; then \
		printf '%s' 'riscv64-unknown-elf-'; \
	else \
		printf '%s' 'riscv32-unknown-elf-'; \
	fi)
