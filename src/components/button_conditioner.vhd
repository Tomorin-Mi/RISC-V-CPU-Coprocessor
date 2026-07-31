-- Conditions a physical push button and generates a single-cycle press pulse.
-- Written by z5535409 for the UNSW COMP3211 Design Project, 2026 T2.

library ieee;
use ieee.std_logic_1164.all;

entity button_conditioner is
    generic (
        STABLE_CYCLES : positive := 200000
    );
    port (
        clk : in std_logic;
        rst : in std_logic;

        button_raw : in std_logic;

        button_level : out std_logic;
        pressed_pulse : out std_logic
    );
end entity;

architecture rtl of button_conditioner is
    signal debounced_level : std_logic;

    signal previous_level : std_logic := '0';
    signal pressed_pulse_reg : std_logic := '0';
begin
    debounce_inst: entity work.debounce
        generic map (
            STABLE_CYCLES => STABLE_CYCLES
        )
        port map (
            clk => clk,
            rst => rst,
            raw => button_raw,
            debounced => debounced_level
        );

    edge_detector: process(clk, rst)
    begin
        if rst = '1' then
            previous_level <= '0';
            pressed_pulse_reg <= '0';

        elsif rising_edge(clk) then
            pressed_pulse_reg <= debounced_level and not previous_level;

            previous_level <= debounced_level;
        end if;
    end process;

    button_level <= debounced_level;
    pressed_pulse <= pressed_pulse_reg;
end architecture;