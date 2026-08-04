-- Board I/O subsystem.
-- Written by z5535409 for the UNSW COMP3211 Design Project, 2026 T2.

library ieee;
use ieee.std_logic_1164.all;

use work.riscv.all;

entity io_subsystem is
    generic (
        CYCLES_PER_DIGIT : positive := 25000
    );
    port (
        clk : in std_logic;
        rst : in std_logic;

        -- Memory-mapped CPU interface.
        addr       : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        write_data : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        write_en   : in std_logic;
        read_data  : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        io_hit     : out std_logic;

        -- Physical Basys3 connections.
        switches_raw : in std_logic_vector(15 downto 0);
        leds         : out std_logic_vector(15 downto 0);
        anode        : out std_logic_vector(3 downto 0);
        segment      : out std_logic_vector(6 downto 0);

        -- Indicates that the requested decimal value exceeded 9999.
        display_overflow : out std_logic
    );
end entity;

architecture structural of io_subsystem is
    signal switches_synced : std_logic_vector(15 downto 0);

    signal sevenseg_binary : std_logic_vector(15 downto 0);
    signal sevenseg_bcd    : std_logic_vector(15 downto 0);
begin
    switch_synchronizer_inst: entity work.switch_synchronizer
        generic map (
            SWITCH_COUNT => 16
        )
        port map (
            clk             => clk,
            rst             => rst,
            switches_raw    => switches_raw,
            switches_synced => switches_synced
        );

    io_controller_inst: entity work.io_controller
        port map (
            clk            => clk,
            rst            => rst,
            addr           => addr,
            write_data     => write_data,
            write_en       => write_en,
            read_data      => read_data,
            op_width       => 1,
            io_hit         => io_hit,
            switches       => switches_synced,
            sevenseg_value => sevenseg_binary,
            leds           => leds
        );

    binary_to_bcd_inst: entity work.binary_to_bcd
        port map (
            binary_value => sevenseg_binary,
            bcd_value    => sevenseg_bcd,
            overflow     => display_overflow
        );

    sevenseg_driver_inst: entity work.sevenseg_driver
        generic map (
            CYCLES_PER_DIGIT => CYCLES_PER_DIGIT
        )
        port map (
            clk     => clk,
            rst     => rst,
            value   => sevenseg_bcd,
            anode   => anode,
            segment => segment
        );
end architecture;