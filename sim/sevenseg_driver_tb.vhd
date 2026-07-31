-- Written by z5531794 for the UNSW COMP3211 Design Project, 2026 T2.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library vunit_lib;
context vunit_lib.vunit_context;

entity sevenseg_driver_tb is
    generic (
        runner_cfg : string
    );
end entity;

architecture tb of sevenseg_driver_tb is
    constant CLOCK_PERIOD : time := 10 ns;
    constant TEST_CYCLES_PER_DIGIT : positive := 2;

    type segment_array_t is array (0 to 15) of std_logic_vector(6 downto 0);
    constant EXPECTED_SEGMENTS : segment_array_t := (
        "0000001", -- 0
        "1001111", -- 1
        "0010010", -- 2
        "0000110", -- 3
        "1001100", -- 4
        "0100100", -- 5
        "0100000", -- 6
        "0001111", -- 7
        "0000000", -- 8
        "0000100", -- 9
        "0001000", -- A
        "1100000", -- b
        "0110001", -- C
        "1000010", -- d
        "0110000", -- E
        "0111000"  -- F
    );

    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal value : std_logic_vector(15 downto 0) := (others => '0');
    signal anode : std_logic_vector(3 downto 0);
    signal segment : std_logic_vector(6 downto 0);
begin
    clock_proc: process
    begin
        loop
            wait for CLOCK_PERIOD / 2;
            clk <= not clk;
        end loop;
    end process;

    uut: entity work.sevenseg_driver
        generic map (
            CYCLES_PER_DIGIT => TEST_CYCLES_PER_DIGIT
        )
        port map (
            clk => clk,
            rst => rst,
            value => value,
            anode => anode,
            segment => segment
        );

    test_main: process
        procedure reset_uut is
        begin
            rst <= '1';
            wait for 1 ns;
            rst <= '0';
            wait for 1 ns;
        end procedure;

        procedure wait_cycles (constant count : positive) is
        begin
            for i in 1 to count loop
                wait until rising_edge(clk);
                wait for 1 ps;
            end loop;
        end procedure;
    begin
        test_runner_setup(runner, runner_cfg);

        while test_suite loop
            if run("Encodes all hexadecimal nibbles with active low segments") then
                -- Keep reset asserted so the scan remains on digit zero while
                -- every combinational segment code is checked.
                rst <= '1';
                wait for 1 ns;
                check_equal(anode, std_logic_vector'("1110"), "Reset did not select the least-significant digit");

                for digit in 0 to 15 loop
                    value <= X"000" & std_logic_vector(to_unsigned(digit, 4));
                    wait for 1 ns;
                    check_equal(
                        segment,
                        EXPECTED_SEGMENTS(digit),
                        "Incorrect active-low segment encoding for digit " & integer'image(digit)
                    );
                end loop;
                rst <= '0';

            elsif run("Scans four nibbles in order at the configured interval") then
                value <= X"1234";
                reset_uut;

                check_equal(anode, std_logic_vector'("1110"), "Scan did not start at digit zero");
                check_equal(segment, EXPECTED_SEGMENTS(4), "Digit zero did not display low nibble");

                wait_cycles(TEST_CYCLES_PER_DIGIT);
                check_equal(anode, std_logic_vector'("1101"), "Scan did not advance to digit one");
                check_equal(segment, EXPECTED_SEGMENTS(3), "Digit one displayed the wrong nibble");

                wait_cycles(TEST_CYCLES_PER_DIGIT);
                check_equal(anode, std_logic_vector'("1011"), "Scan did not advance to digit two");
                check_equal(segment, EXPECTED_SEGMENTS(2), "Digit two displayed the wrong nibble");

                wait_cycles(TEST_CYCLES_PER_DIGIT);
                check_equal(anode, std_logic_vector'("0111"), "Scan did not advance to digit three");
                check_equal(segment, EXPECTED_SEGMENTS(1), "Digit three displayed the wrong nibble");

                wait_cycles(TEST_CYCLES_PER_DIGIT);
                check_equal(anode, std_logic_vector'("1110"), "Scan did not wrap back to digit zero");
                check_equal(segment, EXPECTED_SEGMENTS(4), "Wrapped scan displayed the wrong nibble");

            elsif run("Reset immediately returns the scan to digit zero") then
                value <= X"1234";
                reset_uut;
                wait_cycles(TEST_CYCLES_PER_DIGIT * 2);
                check_equal(anode, std_logic_vector'("1011"), "Test setup did not move scan away from digit zero");

                rst <= '1';
                wait for 1 ns;
                check_equal(anode, std_logic_vector'("1110"), "Reset did not return to digit zero");
                check_equal(segment, EXPECTED_SEGMENTS(4), "Reset digit displayed the wrong nibble");
            end if;
        end loop;

        test_runner_cleanup(runner);
        wait;
    end process;
end architecture;
