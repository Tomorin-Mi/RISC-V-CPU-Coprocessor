-- Routes CPU data accesses among program ROM, shared DMEM, and board I/O.

library ieee;
use ieee.std_logic_1164.all;

use work.riscv.all;

entity system_memory_interconnect is
    port (
        clk : in std_logic;

        core_addr : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        core_write_data : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        core_write_en : in std_logic;
        core_write_width : in natural range 1 to 4;
        core_read_data : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        core_valid : out std_logic;

        rom_addr : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        rom_read_data : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        rom_valid : in std_logic;

        dmem_addr : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        dmem_read_data : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        dmem_valid : in std_logic;
        dmem_write_data : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        dmem_write_en : out std_logic;
        dmem_write_width : out natural range 1 to 4;

        io_addr : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        io_write_data : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        io_write_en : out std_logic;
        io_read_data : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        io_hit : in std_logic
    );
end entity;

architecture rtl of system_memory_interconnect is
begin
    rom_addr <= core_addr;
    dmem_addr <= core_addr;
    io_addr <= core_addr;

    dmem_write_data <= core_write_data;
    dmem_write_width <= core_write_width;
    io_write_data <= core_write_data;

    dmem_write_en <= core_write_en and dmem_valid and not io_hit and not rom_valid;
    io_write_en <= core_write_en and io_hit;

    core_read_data <=
        io_read_data when io_hit = '1' else
        rom_read_data when rom_valid = '1' else
        dmem_read_data;

    core_valid <= io_hit or rom_valid or dmem_valid;

    access_checks: process(clk)
    begin
        if rising_edge(clk) then
            assert not (core_write_en = '1' and rom_valid = '1')
                report "CPU attempted to write to program ROM"
                severity failure;

            assert not (
                core_write_en = '1' and
                io_hit = '0' and rom_valid = '0' and dmem_valid = '0')
                report "CPU attempted to write to an unmapped address"
                severity failure;
        end if;
    end process;
end architecture;
