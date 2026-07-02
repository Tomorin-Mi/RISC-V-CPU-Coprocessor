-- Writeback stage.
--  - Written by z5488646 for the UNSW COMP3211 Design Project, 2026 T2.

library ieee;
use ieee.std_logic_1164.all;

use work.riscv.all;
use work.implementation.all;

entity writeback is
    port (
        valid_in : in std_logic;
        writeback_source : in writeback_source_t;
        register_write_en : in std_logic;
        register_write_addr : in natural range 0 to X_REG_COUNT - 1;
        execute_write_value : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        memory_write_value : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);

        write_en : out std_logic;
        write_addr : out natural range 0 to X_REG_COUNT - 1;
        write_data : out std_logic_vector (REGISTER_WIDTH - 1 downto 0)
    );
end writeback;

architecture behavioural of writeback is
begin
    -- This one is relatively simple - all it does is multiplex the write line and control the enable line.
    write_en <= valid_in and register_write_en;
    write_addr <= register_write_addr;
    write_data <= execute_write_value when writeback_source = ALU else memory_write_value;
end architecture;