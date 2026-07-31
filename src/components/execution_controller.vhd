-- Controls processor run, pause, and single-cycle execution.
-- Written by z5535409 for the UNSW COMP3211 Design Project, 2026 T2.

library ieee;
use ieee.std_logic_1164.all;

entity execution_controller is
    port (
        clk : in std_logic;
        rst : in std_logic;
        run_toggle_pulse : in std_logic;
        step_pulse : in std_logic;
        core_enable : out std_logic;
        running_out : out std_logic
    );
end entity;

architecture rtl of execution_controller is
    type execution_state_t is (
        PAUSED,
        RUNNING
    );

    signal state : execution_state_t := PAUSED;
begin
    state_update: process(clk, rst)
    begin
        if rst = '1' then
            state <= PAUSED;

        elsif rising_edge(clk) then
            if run_toggle_pulse = '1' then
                case state is
                    when PAUSED =>
                        state <= RUNNING;

                    when RUNNING =>
                        state <= PAUSED;
                end case;
            end if;
        end if;
    end process;

    running_out <= '1' when state = RUNNING else '0';

    core_enable <= '1'
        when state = RUNNING
        or (
            state = PAUSED
            and step_pulse = '1'
            and run_toggle_pulse = '0'
        )
        else '0';
end architecture;