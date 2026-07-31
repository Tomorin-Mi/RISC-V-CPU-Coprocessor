-- Combinational/LUT instruction memory for synthesis to a Basys3 Artix 7.
--   - Written by z5488646 for the UNSW COMP3211 Design Project, 26T2.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;
use work.assignment.all;

entity board_instruction_memory is
    generic (
        imem_contents : imem_init_vec_t
    );
    port (
        instr_mem_addr : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        instr_mem_data : out std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0);
        instr_mem_valid : out std_logic
    );
end entity;

architecture behavioural of board_instruction_memory is
begin
    imem_proc: process (instr_mem_addr) begin
        -- The maximum 'valid' address here is such that the read word is all valid. Ideally code compiled to this should pad the array as appropriate,
        -- particularly if .rodata is being placed at the end of imem.
        if unsigned(instr_mem_addr) < unsigned(IMEM_START) or (unsigned(instr_mem_addr) - unsigned(IMEM_START)) > (imem_contents'length - 4) then
            instr_mem_data <= (others => '0');
            instr_mem_valid <= '0';
        else
            instr_mem_data(31 downto 24) <= imem_contents(to_integer(unsigned(instr_mem_addr) - unsigned(IMEM_START)) + 0);
            instr_mem_data(23 downto 16) <= imem_contents(to_integer(unsigned(instr_mem_addr) - unsigned(IMEM_START)) + 1);
            instr_mem_data(15 downto 8)  <= imem_contents(to_integer(unsigned(instr_mem_addr) - unsigned(IMEM_START)) + 2);
            instr_mem_data(7 downto 0)   <= imem_contents(to_integer(unsigned(instr_mem_addr) - unsigned(IMEM_START)) + 3);
            instr_mem_valid <= '1';
        end if;
    end process;
end architecture;
