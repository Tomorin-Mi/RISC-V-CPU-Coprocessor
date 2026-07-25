-- Fetch stage.
--  - Written by z5488646 for the UNSW COMP3211 Design Project, 2026 T2.

-- For now, this is stubbed to use combinational LUT-based instruction memory.
-- I will re-write it to use a more familiar memory interface, including BUSY/VALID
-- signal handling, later.

-- NOTE: This also adjusts reads such that a PC of 0x80000000 will return the instruction
-- at index 0, 0x80000004 returns the instruction at index 1, etc. The way of doing that
-- is just masking the MSB, hence a fetch at 0x00000000 will return the same instruction
-- as a fetch at 0x80000000.

-- NOTE: This does not handle endian conversions, which will need to be done
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;

entity fetch is
    port (
        pc : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        instr_mem_addr_bus : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        instr_mem_data_bus : in std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0);
        instr_mem_valid : in std_logic;
        instr : out std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0);
        instr_pc : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        valid : out std_logic
    );
end fetch;

architecture rtl of fetch is
begin
    -- TODO don't do combinational memory.
    valid <= instr_mem_valid;
    instr <= instr_mem_data_bus;
    instr_mem_addr_bus <= pc;
    instr_pc <= pc;
end architecture;