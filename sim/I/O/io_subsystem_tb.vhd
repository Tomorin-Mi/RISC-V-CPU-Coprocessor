library ieee;
use ieee.std_logic_1164.all;

library vunit_lib;
context vunit_lib.vunit_context;

use work.riscv.all;
use work.implementation.all;

entity io_subsystem_tb is
    generic (runner_cfg : string);
end entity;

architecture tb of io_subsystem_tb is
    constant CLOCK_PERIOD : time := 10 ns;

    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal addr : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := (others => '0');
    signal write_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := (others => '0');
    signal write_en : std_logic := '0';
    signal read_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal io_hit : std_logic;
    signal switches_raw : std_logic_vector(15 downto 0) := (others => '0');
    signal leds : std_logic_vector(15 downto 0);
    signal anode : std_logic_vector(3 downto 0);
    signal segment : std_logic_vector(6 downto 0);
    signal display_overflow : std_logic;
begin
    clk <= not clk after CLOCK_PERIOD / 2;

    uut: entity work.io_subsystem
        generic map (
            CYCLES_PER_DIGIT => 1
        )
        port map (
            clk => clk,
            rst => rst,
            addr => addr,
            write_data => write_data,
            write_en => write_en,
            read_data => read_data,
            io_hit => io_hit,
            switches_raw => switches_raw,
            leds => leds,
            anode => anode,
            segment => segment,
            display_overflow => display_overflow
        );

    main: process
        variable seen_digits : std_logic_vector(3 downto 0);

        procedure reset_uut is
        begin
            addr <= (others => '0');
            write_data <= (others => '0');
            write_en <= '0';
            switches_raw <= (others => '0');
            rst <= '1';
            wait for 1 ns;
            rst <= '0';
            wait until falling_edge(clk);
        end procedure;

        procedure write_byte(
            constant target : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
            constant value : std_logic_vector(7 downto 0)
        ) is
        begin
            wait until falling_edge(clk);
            addr <= target;
            write_data <= X"000000" & value;
            write_en <= '1';
            wait until rising_edge(clk);
            wait for 1 ps;
            write_en <= '0';
        end procedure;
    begin
        test_runner_setup(runner, runner_cfg);

        while test_suite loop
            if run("Reset clears subsystem outputs") then
                switches_raw <= X"FFFF";
                addr <= IO_SEGOUT_SW_LO;
                rst <= '1';
                wait for 1 ns;

                check_equal(leds, std_logic_vector'(X"0000"), "Reset did not clear LEDs");
                check_equal(read_data, std_logic_vector'(X"00000000"), "Reset did not clear switch input");
                check_equal(display_overflow, '0', "Overflow was high after reset");
                check_equal(anode, std_logic_vector'("1110"), "Reset did not select digit zero");
                check_equal(segment, std_logic_vector'("0000001"), "Reset display was not zero");

                rst <= '0';

            elsif run("Switches pass through synchronizer to mapped reads") then
                reset_uut;
                addr <= IO_SEGOUT_SW_LO;
                switches_raw <= X"A5C3";
                wait for 1 ns;

                check_equal(read_data, std_logic_vector'(X"00000000"), "Switch changed before clocking");

                wait until rising_edge(clk);
                wait for 1 ps;
                check_equal(read_data, std_logic_vector'(X"00000000"), "Switch bypassed first synchronizer stage");

                wait until rising_edge(clk);
                wait for 1 ps;
                check_equal(read_data, std_logic_vector'(X"C3000000"), "Low switch byte was incorrect");
                check_equal(io_hit, '1', "Switch address did not assert io_hit");

                addr <= IO_SEGOUT_SW_HI;
                wait for 1 ns;
                check_equal(read_data, std_logic_vector'(X"A5000000"), "High switch byte was incorrect");
                check_equal(io_hit, '1', "High switch address did not assert io_hit");

            elsif run("Mapped writes drive LEDs and decimal display") then
                reset_uut;

                write_byte(IO_SEGOUT_LED_LO, X"CD");
                write_byte(IO_SEGOUT_LED_HI, X"AB");
                check_equal(leds, std_logic_vector'(X"ABCD"), "LED output was incorrect");

                write_byte(IO_SEGOUT_LO, X"D2");
                write_byte(IO_SEGOUT_HI, X"04");
                check_equal(display_overflow, '0', "Valid value caused display overflow");

                seen_digits := "0000";

                for i in 1 to 4 loop
                    wait until rising_edge(clk);
                    wait for 1 ps;

                    case anode is
                        when "1110" =>
                            seen_digits(0) := '1';
                            check_equal(segment, std_logic_vector'("1001100"), "Ones digit was not 4");
                        when "1101" =>
                            seen_digits(1) := '1';
                            check_equal(segment, std_logic_vector'("0000110"), "Tens digit was not 3");
                        when "1011" =>
                            seen_digits(2) := '1';
                            check_equal(segment, std_logic_vector'("0010010"), "Hundreds digit was not 2");
                        when "0111" =>
                            seen_digits(3) := '1';
                            check_equal(segment, std_logic_vector'("1001111"), "Thousands digit was not 1");
                        when others =>
                            check(false, "Invalid anode pattern");
                    end case;
                end loop;

                check_equal(seen_digits, std_logic_vector'("1111"), "Not all display digits were scanned");

            elsif run("Display overflow propagates through subsystem") then
                reset_uut;

                write_byte(IO_SEGOUT_LO, X"10");
                write_byte(IO_SEGOUT_HI, X"27");
                check_equal(display_overflow, '1', "Value 10000 did not cause overflow");

                for i in 1 to 4 loop
                    wait until rising_edge(clk);
                    wait for 1 ps;
                    check_equal(segment, std_logic_vector'("0000100"), "Overflow display was not saturated to 9999");
                end loop;

                write_byte(IO_SEGOUT_LO, X"0F");
                write_byte(IO_SEGOUT_HI, X"27");
                check_equal(display_overflow, '0', "Value 9999 caused overflow");
            end if;
        end loop;

        test_runner_cleanup(runner);
        wait;
    end process;
end architecture;
