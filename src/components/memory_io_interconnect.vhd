-- Routes processor data-memory accesses to either data memory or board I/O.
-- Written by z5535409 for the UNSW COMP3211 Design Project, 2026 T2.

library ieee;
use ieee.std_logic_1164.all;

use work.riscv.all;

entity memory_io_interconnect is
    port (
        -- Processor-side interface.
        core_addr : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        core_write_data : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        core_write_en : in std_logic;
        core_write_width : in natural range 1 to 4;
        core_read_data : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        core_valid : out std_logic;

        -- External data-memory interface.
        dmem_addr : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        dmem_read_data : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        dmem_valid : in std_logic;
        dmem_write_data : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        dmem_write_en : out std_logic;
        dmem_write_width : out natural range 1 to 4;

        -- I/O subsystem interface.
        io_addr : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        io_write_data : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        io_write_en : out std_logic;
        io_read_data : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        io_hit : in std_logic
    );
end entity;

architecture rtl of memory_io_interconnect is
begin
    dmem_addr <= core_addr;
    io_addr <= core_addr;

    dmem_write_data <= core_write_data;
    dmem_write_width <= core_write_width;
    io_write_data <= core_write_data;

    dmem_write_en <= core_write_en and not io_hit;
    io_write_en <= core_write_en and io_hit;

    core_read_data <= io_read_data when io_hit = '1' else dmem_read_data;

    core_valid <= '1' when io_hit = '1' else dmem_valid;
end architecture;