# COMP3211 Design Project

This repository contains the HDL code of the COMP3211 design project for 2026 T2.

Specifically, it implements:
- A single core processor, with RISC-V's ISA (RV32I),
- Three vector operations that perform operations on 512-bit vectors (with 8-bit values, hence up to 64 elements), specifically:
    - `VADD`, which adds two vectors,
    - `VSCALE`, which scales a vector by an integer,
    - `VCLIP`, which will copy a vector to a new location, clamping its elements to a maximum of `0x40`.
- A co-processor that performs the above.

Also contained in the `docs/` directory are several pieces of project documentation:

- `docs/task.md` contains a description of what needs designing, implementation, testing, and which components require formal verification.
- `docs/plan.md` contains the project plan, breaking the items in `docs/task.md` into milestones, including an owner and internal deadline. This also includes allocations of roles to individual team members.


# Setup and Usage

The project is mostly driven through the `Makefile`. You must have GNU make installed and available in your PATH, as well as certain tools depending on what you are doing.

A development container is provided that allows use of the tools for testing. Implementation and bitstream generation is done via AMD Vivado using its own synthesizer instead of Yosys.

## Development

All test benches are written for the VUnit unit testing framework. This requires `ghdl` and VUnit itself (including a Python interpreter) installed and available in your `PATH`.

You can run the tests either by running `run.py` or by running `make test`. Either of these will run all test benches properly set up in `sim/`.

This will produce waveform files in `vunit_out/test_output/{test directory}/ghdl/wave.ghw`. These can be run in a waveform viewer of your choosing (GTKWave/Surfer/etc), noting that Vivado is not compatible with these.

## Verification

Certain source files will eventually have PSL annotations added for formal verification. These can be run using `make verify`, requiring Yosys, SymbiYosys/sby, and Bitwuzla installed.

## Building

Since this targets a Basys3 on actual hardware, one can build the design for a Basys3 using Vivado with `make build`. The output of this is a `.bit` file that can be opened in Vivado's hardware manager and flashed to the Basys3 (alternatively, `openfpgaloader` is a much quicker experience).

## Ejection into Vivado

[TODO] If necessary or desired, running `make eject` will produce a `.xdc` project file that can be opened in Vivado.

This should only be required if you want to use Vivado's graphical tools, e.g., breakdowns of resource usage or timing. Modifications must only be made to existing files. If you want to add a new file, add it to `src/` or `sim/`, run `make clean`, then run `make eject` again.

Vivado will not run the test benches, as Vivado's simulator does not simulate parts of VHDL-1993 and VHDL-2008 that VUnit requires to run.

# Instructions for Contributions

- Do not touch any comments that start with `-- psl` or the line below them. These are annotations for verification.

- You are not able to push to the `main` branch directly. You must open a merge request. This will also run the unit tests, so you can check if anything is broken prior to merging.