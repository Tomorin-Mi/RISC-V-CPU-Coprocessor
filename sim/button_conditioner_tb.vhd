-- Written by z5531794 for the UNSW COMP3211 Design Project, 2026 T2.
library ieee;
use ieee.std_logic_1164.all;

library vunit_lib;
context vunit_lib.vunit_context;

entity button_conditioner_tb is
    generic (
        runner_cfg : string
    );
end entity;

architecture tb of button_conditioner_tb is
    constant CLOCK_PERIOD : time := 10 ns;
    constant TEST_STABLE_CYCLES : positive := 3;
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal button_raw : std_logic := '0';
    signal button_level : std_logic;
    signal pressed_pulse : std_logic;
begin
    clock_proc: process
    begin
        loop
            wait for CLOCK_PERIOD / 2;
            clk <= not clk;
        end loop;
    end process;

    uut: entity work.button_conditioner
        generic map (
            STABLE_CYCLES => TEST_STABLE_CYCLES
        )
        port map (
            clk => clk,
            rst => rst,
            button_raw => button_raw,
            button_level => button_level,
            pressed_pulse => pressed_pulse
        );

    test_main: process
        procedure wait_cycles (constant count : positive) is
        begin
            for i in 1 to count loop
                wait until rising_edge(clk);
                wait for 1 ps;
            end loop;
        end procedure;

        procedure reset_uut is
        begin
            button_raw <= '0';
            rst <= '1';
            wait for 1 ns;
            rst <= '0';
            wait until falling_edge(clk);
        end procedure;
    begin
        test_runner_setup(runner, runner_cfg);
        while test_suite loop
            if run("Reset clears level and pulse") then
                reset_uut;
                check_equal(button_level, '0', "Button level was high after reset");
                check_equal(pressed_pulse, '0', "Press pulse was high after reset");

            elsif run("Short bounce does not generate a press") then
                reset_uut;
                button_raw <= '1';
                wait_cycles(TEST_STABLE_CYCLES - 1);
                wait until falling_edge(clk);
                button_raw <= '0';

                for i in 1 to (2 + TEST_STABLE_CYCLES + 2) loop
                    wait until rising_edge(clk);
                    wait for 1 ps;
                    check_equal(button_level, '0', "Short bounce changed the conditioned level");
                    check_equal(pressed_pulse, '0', "Short bounce generated a press pulse");
                end loop;

            elsif run("Stable press generates exactly one pulse while held") then
                reset_uut;
                button_raw <= '1';
                wait_cycles(2 + TEST_STABLE_CYCLES);
                check_equal(button_level, '1', "Stable press did not assert button level");
                check_equal(pressed_pulse, '0', "Press pulse appeared before the edge detector cycle");
                wait_cycles(1);
                check_equal(pressed_pulse, '1', "Stable press did not generate a pulse");
                check_equal(button_level, '1', "Button level dropped during press pulse");

                for i in 1 to 4 loop
                    wait until rising_edge(clk);
                    wait for 1 ps;
                    check_equal(button_level, '1', "Held button did not remain high");
                    check_equal(pressed_pulse, '0', "Held button generated a repeated pulse");
                end loop;

            elsif run("Release produces no pulse and permits a second press") then
                reset_uut;
                button_raw <= '1';
                wait_cycles(2 + TEST_STABLE_CYCLES + 2);

                wait until falling_edge(clk);
                button_raw <= '0';

                for i in 1 to (2 + TEST_STABLE_CYCLES + 1) loop
                    wait until rising_edge(clk);
                    wait for 1 ps;
                    check_equal(pressed_pulse, '0', "Button release generated a press pulse");
                end loop;
                check_equal(button_level, '0', "Stable release did not clear button level");

                wait until falling_edge(clk);
                button_raw <= '1';
                wait_cycles(2 + TEST_STABLE_CYCLES);
                check_equal(button_level, '1', "Second stable press was not accepted");
                wait_cycles(1);
                check_equal(pressed_pulse, '1', "Second stable press did not generate a new pulse");
            end if;
        end loop;

        test_runner_cleanup(runner);
        wait;
    end process;
end architecture;
