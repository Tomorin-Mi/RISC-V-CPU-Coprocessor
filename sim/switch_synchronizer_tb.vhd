-- Written by z5535409 for the UNSW COMP3211 Design Project, 2026 T2.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.numeric_std_unsigned.all;

library vunit_lib;
context vunit_lib.vunit_context;

entity switch_synchronizer_tb is
    generic (
        runner_cfg : string
    );
end entity;

architecture tb of switch_synchronizer_tb is
    constant CLOCK_PERIOD      : time := 10 ns;
    constant TEST_SWITCH_COUNT : positive := 16;

    signal clk : std_logic := '0';
    signal rst : std_logic := '1';

    signal switches_raw : std_logic_vector(TEST_SWITCH_COUNT - 1 downto 0) := (others => '0');

    signal switches_synced : std_logic_vector(TEST_SWITCH_COUNT - 1 downto 0);
begin
    clock_proc: process
    begin
        loop
            wait for CLOCK_PERIOD / 2;
            clk <= not clk;
        end loop;
    end process;

    uut: entity work.switch_synchronizer
        generic map (
            SWITCH_COUNT => TEST_SWITCH_COUNT
        )
        port map (
            clk             => clk,
            rst             => rst,
            switches_raw    => switches_raw,
            switches_synced => switches_synced
        );

    test_main: process
    begin
        test_runner_setup(runner, runner_cfg);

        while test_suite loop
            if run("Reset clears synchronised switches") then
                rst <= '0';
                switches_raw <= X"A5A5";

                wait until rising_edge(clk);
                wait until rising_edge(clk);
                wait for 1 ps;

                check_equal(
                    unsigned(switches_synced),
                    unsigned'(X"A5A5"),
                    "Test setup failed to propagate the switch value"
                );

                rst <= '1';
                wait for 1 ns;

                check_equal(
                    unsigned(switches_synced),
                    unsigned'(X"0000"),
                    "Synchronised switches were not cleared by reset"
                );
            end if;

            if run("Switch inputs pass through two synchroniser stages") then
                rst <= '1';
                switches_raw <= X"0000";

                wait for CLOCK_PERIOD * 2;
                wait until falling_edge(clk);

                rst <= '0';
                switches_raw <= X"A5A5";

                wait until rising_edge(clk);
                wait for 1 ps;

                check_equal(
                    unsigned(switches_synced),
                    unsigned'(X"0000"),
                    "Output changed before the second synchroniser stage"
                );

                wait until rising_edge(clk);
                wait for 1 ps;

                check_equal(
                    unsigned(switches_synced),
                    unsigned'(X"A5A5"),
                    "Output did not update after two synchroniser stages"
                );
            end if;
        end loop;

        test_runner_cleanup(runner);
        wait;
    end process;
end architecture;