-- Fetch stage.
--  - Written by z5488646 for the UNSW COMP3211 Design Project, 2026 T2.

-- For now, this assumes combinational LUT-based instruction memory. We leave
-- bus contention with DMEM to the top-level module.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;
use work.functions.all;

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
    instr <= swap_endianess(instr_mem_data_bus);
    instr_mem_addr_bus <= pc;
    instr_pc <= pc;
end architecture;