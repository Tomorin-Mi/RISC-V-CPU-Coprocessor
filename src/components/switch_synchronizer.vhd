-- Synchronises physical switch inputs to the processor clock domain.
-- Written by z5535409 for the UNSW COMP3211 Design Project, 2026 T2.

library ieee;
use ieee.std_logic_1164.all;

entity switch_synchronizer is
    generic (
        SWITCH_COUNT : positive := 16
    );
    port (
        clk : in std_logic;
        rst : in std_logic;
        switches_raw : in std_logic_vector(SWITCH_COUNT - 1 downto 0);
        switches_synced : out std_logic_vector(SWITCH_COUNT - 1 downto 0)
    );
end entity;

architecture rtl of switch_synchronizer is
    signal switches_meta :
        std_logic_vector(SWITCH_COUNT - 1 downto 0) := (others => '0');

    signal switches_sync_reg : std_logic_vector(SWITCH_COUNT - 1 downto 0) := (others => '0');
begin
    synchronise: process(clk, rst)
    begin
        if rst = '1' then
            switches_meta <= (others => '0');
            switches_sync_reg <= (others => '0');

        elsif rising_edge(clk) then
            switches_meta <= switches_raw;
            switches_sync_reg <= switches_meta;
        end if;
    end process;

    switches_synced <= switches_sync_reg;
end architecture;