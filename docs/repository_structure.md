# Repository Structure

This file describes the purpose of each directory in `src` and `sim`, and what certain files are.

# System and dot files

## `.gitlab-ci.yml`

Definitions of CI workflows for running unit tests and formal verification (eventually).

## `.devcontainer/Dockerfile`

Dockerfile, or instructions for building a Docker image, for the image containing development tools.

## `.devcontainer/devcontainer.json`

JSON file describing the development container, including pointing to the Dockerfile. VS Code reads this to determine how to set up, build, and run the development container.

## `run.py`

Python script that invokes VUnit, which is the open-source VHDL unit testing framework used for testing.

# Code

## `src/`

Design-specific sources. This is strictly synthesizable VHDL, which defines the actual core, the co-processor, and other infrastructure.

### `src/pkg`

Packages defining constants or magic numbers. These are where any RISC-V details like opcode encodings or implementation details like pipeline register types are defined.

### `src/core`

The CPU core itself.

### `src/components`

Any components ancillary to or used by pipeline stages. This includes the forwarding unit, the register file, and others.

### `src/pipeline`

Pipeline stages. These are combinational, save for those that interact with memory (fetch and memory, specifically).

### `src/basys3`

Basys3-specific files. This defines the component used for BRAM-backed memory (noting this is shared between instructions and data to avoid Vivado optimizing the register file).

## `sim/`

Simulation-specific sources. These include all test benches, and any packages defining procedures, functions, or types used only in testing.

### `sim/basic`

Basic tests of instructions, including hazard handling.

### `sim/exceptions`

Testing of exceptions. These are triggered by certain conditions, as defined by RISC-V.

### `sim/uart`

Contains (eventual) tests of the UART interface exposed by the core.