-- Written by z5531794 for the UNSW COMP3211 Design Project, 2026 T2.

library ieee;
use ieee.std_logic_1164.all;

library vunit_lib;
context vunit_lib.vunit_context;

entity debounce_tb is
    generic (
        runner_cfg : string
    );
end entity;

architecture tb of debounce_tb is
    constant CLOCK_PERIOD : time := 10 ns;
    constant TEST_STABLE_CYCLES : positive := 3;

    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal raw : std_logic := '0';
    signal debounced : std_logic;
begin
    clock_proc: process
    begin
        loop
            wait for CLOCK_PERIOD / 2;
            clk <= not clk;
        end loop;
    end process;

    uut: entity work.debounce
        generic map (
            STABLE_CYCLES => TEST_STABLE_CYCLES
        )
        port map (
            clk => clk,
            rst => rst,
            raw => raw,
            debounced => debounced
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
            raw <= '0';
            rst <= '1';
            wait for 1 ns;
            rst <= '0';
            wait until falling_edge(clk);
        end procedure;
    begin
        test_runner_setup(runner, runner_cfg);

        while test_suite loop
            if run("Reset clears the debounced output") then
                reset_uut;
                raw <= '1';
                wait_cycles(2 + TEST_STABLE_CYCLES);
                check_equal(debounced, '1', "Test setup did not assert debounced output");

                rst <= '1';
                wait for 1 ns;
                check_equal(debounced, '0', "Reset did not clear debounced output");

            elsif run("Rejects a pulse shorter than the stability interval") then
                reset_uut;

                raw <= '1';
                wait_cycles(TEST_STABLE_CYCLES - 1);
                wait until falling_edge(clk);
                raw <= '0';

                for i in 1 to 2 + TEST_STABLE_CYCLES loop
                    wait until rising_edge(clk);
                    wait for 1 ps;
                    check_equal(debounced, '0', "Short raw pulse changed debounced output");
                end loop;

            elsif run("Accepts stable high only after synchronisation and filtering") then
                reset_uut;
                raw <= '1';

                wait_cycles(2 + TEST_STABLE_CYCLES - 1);
                check_equal(debounced, '0', "Stable high was accepted too early");

                wait_cycles(1);
                check_equal(debounced, '1', "Stable high was not accepted");

            elsif run("Accepts a stable release after the filtering interval") then
                reset_uut;
                raw <= '1';
                wait_cycles(2 + TEST_STABLE_CYCLES);
                check_equal(debounced, '1', "Test setup did not accept stable press");

                wait until falling_edge(clk);
                raw <= '0';

                wait_cycles(2 + TEST_STABLE_CYCLES - 1);
                check_equal(debounced, '1', "Stable release was accepted too early");

                wait_cycles(1);
                check_equal(debounced, '0', "Stable release was not accepted");
            end if;
        end loop;

        test_runner_cleanup(runner);
        wait;
    end process;
end architecture;
