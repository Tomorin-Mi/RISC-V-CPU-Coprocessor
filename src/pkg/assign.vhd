-- Assignment details definition package.
--  - Written by z5488646 for the UNSW COMP3211 Design Project, 2026 T2.

library ieee;
use ieee.std_logic_1164.all;

use work.riscv.all;

-- This package contains the co-processor details. To use any constants defined in here,
-- after you have the usual `use ieee.std_logic_1164.all` line in a VHDL file, you need
-- to also have `use work.assignment.all`. This will "include" this package, allowing you
-- to use those constants.
package assignment is

    -- Co-processor instructions:
    -- Each of the three co-processor instructions is an S-type instruction.
    constant OP_COPROC : opcode_t := "0001011";

    -- All co-processor instructions are S-type, meaning that their binary representation is:
    -- |-----------|---------|---------|-------|---------|-----------|
    -- |  0000000  |  00000  |  00000  |  000  |  00000  |  0001011  |
    -- |-----------|---------|---------|-------|---------|-----------|
    -- | imm[11:5] |   rs2   |   rs1   |funct3 | imm[4:0]|  opcode   |
    -- |-----------|---------|---------|-------|---------|-----------|
    --
    -- This means that the immediate is split into two parts. The decoder
    -- should join these and sign-extend them if necessary. funct3 is the
    -- actual function we perform via the co-processor, where it is one of
    -- the three values below. Any value that is not specified below is an
    -- error, and should cause a simulation to fail (on the board, it should
    -- be ignored for now). The opcode is constant, and rs1/rs2 are the
    -- indices of the operands.
    --
    -- You can copy-paste, edit, and join the bits above when writing tests.
    -- When we're working in C, we will use wrapper functions around these
    -- for ease of use.
    constant OP_VADD : funct3_t := "000";
    constant OP_VSCALE : funct3_t := "001";
    constant OP_VCLIP : funct3_t := "010";

    -- The accelerator operates on fixed 64-element, unsigned 8-bit vectors.
    -- Keep the completion byte in the first 4 KiB so both the simulation RAM
    -- and the smaller synthesized BRAM configuration can address it.
    constant COPROC_VECTOR_LEN : positive := 64;
    constant VCLIP_MAX : std_logic_vector(7 downto 0) := X"40";
    constant COPROC_STATUS_ADDR : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := X"0000400A";

    -- Instruction memory initializer for the board. This is configurable in the marshal script
    -- as to what program gets run here.
    constant SYNTH_IMEM_SIZE_LIM : natural := 65536;
    type imem_init_vec_t is array (natural range <>) of std_logic_vector (7 downto 0);

    constant IMEM_INIT_ACTIVE_PROGRAM : imem_init_vec_t := (
        -- === BEGIN SYNTH_IMEM_INIT ===
        X"00", X"00", X"00", X"00"
        -- === END SYNTH_IMEM_INIT ===
    );
end package;
