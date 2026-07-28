# Programs

This directory contains assembly/C code that gets assembled/compiled using a GCC instance targetting RISC-V. The resultant `.bin` files are then assembled via Python script into VHDL source files to be used as power-on values for IMEM and DMEM.

## `sim`

There are three tests in this directory, described below. Running `make compile_test` will compile each of these, substituting the template strings in `sim/c/ref.vhd` as appropriate (for the assembly only tests, this will just set IMEM, and for the C tests defining constants, it will set IMEM to the `.text` section of the generated ELF, and initialise the lower part of DMEM with `.bss` and `.data`).

### `fib_as`

This is a replica of the Fibonnaci number calculator present in the `control_flow.vhd` testbench, but in assembly. The main purpose of this is to check that assembled code is correctly interpreted by the processor.

### `fib_c`

This is the same as `fib_as`, but it uses C instead. Assembly code is still present, but only to set up the stack pointer and jump to C, and for inline ASM to write the results to defined registers for validation.

### `sha256`

This is a C program that calculates the SHA-256 hash of some pre-determined strings. This is a much more thorough exercise of the processor's functionality, hence why it comes last.

The C code is mostly adapted from the OpenSSL project's implementation of SHA-256. All credit for this algorithm and its implementation goes to the contributors of the OpenSSL project. The reference file can be found at https://github.com/openssl/openssl/blob/971b8d060e52499d6ffd2f9ca697fe23f72a629a/crypto/sha/sha256.c.

## `synth`

This contains the two programs we actually use: The benchmarks.

These are compiled selectively to `pkg/assign.vhd`, via either `make bench_no_coproc` or `make bench_coproc`. They also get used by a simulation which gauges the exact number of cycles before they complete (defined as performing the write to the 7-segment display with the computed result) to compare speed, which occurs with the sim tests when `make compile_test` is run.

### `bench_no_coproc`

The benchmark program with no co-processor speed-up. Since we intentionally didn't implement the integer multiplication extension, this should be quite slow.

### `bench_coproc`

The benchmark program with the co-processor, which should be quicker then `bench_no_coproc`.