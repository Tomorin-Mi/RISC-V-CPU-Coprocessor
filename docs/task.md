# Task Breakdown - General Overview

The specification prescribes:

- Design/implementation of an ISA for a general purpose pipelined processor,
- Design/implementation of extension instructions that drive the co-processor,
- The co-processor itself.

In addition to the specification, the following extensions are present as "stretch goals", in that they will be implemented if time permits:

- A UART serial interface to allow textual communication with a computer.
- Implementation of RISC-V's integer multiplication and control/status register extensions (M and Zicsr).
- Caching of instructions and data (in separate caches).
- Coherence between the caches.
- Implementation of RISC-V's atomic extensions.

# General Purpose Processor Task Breakdown

The chosen ISA for this is RISC-V (RV32I), which has an existing ecosystem of tools, particularly easily compiled versions of GCC and LLVM targetting it. This is designed to be as simple as possible to implement on hardware, and hence is a good fit for the restrictive nature of the Artix7 on the Basys3.

Hence, this requires implementation of:

- The ISA's constants (opcodes, register/instruction widths, etc),
- Each pipeline stage, temporarily using combinational instruction and data memory,
- A hazard detector and forwarding unit, alongside stall and flush mechanisms,
- Base arithmetic instructions,
- Base memory instructions,
- Branch and jump instructions,
- Stalling for `FENCE`, noting it has little/no effect without multiple cores/harts.
