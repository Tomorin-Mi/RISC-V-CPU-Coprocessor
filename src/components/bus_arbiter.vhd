-- Bus arbiter.
--    - Written by z5488646 for the UNSW COMP3211 Design Project, 26T2.
--
-- Because we're compiling (glorious) C to assembly to run on our processor,
-- the C compiler may emit large constants in the .rodata section. Because
-- this is stored alongside instruction memory, we need to be able to access
-- instruction memory in reads from the memory stage.
--
-- The issue is that the fetch stage invariably attempts to drive the instruction
-- memory address signal with the program counter, which would otherwise result
-- in multi-driving instruction memory and fetching an instruction that is all
-- 'X', failing tests and causing undefined behaviour in the design. To stop that
-- from happening, we define this unit as a mux for the instruction memory address
-- line.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;

entity bus_arbiter is
    port (
        -- Reader 1 is the 'primary' reader (fetch), and reader 2 is the
        -- 'secondary' reader (memory).
        reader_1_addr : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        reader_1_en : in std_logic;
        reader_2_addr : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        reader_2_en : in std_logic;

        effective_addr : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        reader_2_active : out std_logic
    );
end entity;

architecture behavioural of bus_arbiter is
begin
    reader_2_active <= reader_2_en;

    bus_arbiter_proc: process (all) begin
        if (reader_2_en = '1') then
            effective_addr <= reader_2_addr;
        elsif (reader_1_en = '0') then
            effective_addr <= (others => '0');
        else
            effective_addr <= reader_1_addr;
        end if;
    end process;
end architecture;