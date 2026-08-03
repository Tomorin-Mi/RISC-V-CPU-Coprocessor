-- Tests the binary-to-BCD converter.
-- Written by z5535409 for the UNSW COMP3211 Design Project, 2026 T2.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library vunit_lib;
context vunit_lib.vunit_context;

entity binary_to_bcd_tb is
    generic (
        runner_cfg : string
    );
end entity;

architecture tb of binary_to_bcd_tb is
    signal binary_value : std_logic_vector(15 downto 0) := (others => '0');
    signal bcd_value : std_logic_vector(15 downto 0);
    signal overflow : std_logic;
begin
    uut: entity work.binary_to_bcd
        port map (
            binary_value => binary_value,
            bcd_value    => bcd_value,
            overflow     => overflow
        );

    test_main: process
        procedure check_conversion (
            constant input_value      : natural;
            constant expected_bcd     : std_logic_vector(15 downto 0);
            constant expected_overflow: std_logic
        ) is
        begin
            binary_value <= std_logic_vector(to_unsigned(input_value, binary_value'length));

            wait for 1 ns;

            check_equal(
                bcd_value,
                expected_bcd,
                "Incorrect BCD conversion for "
                    & integer'image(input_value)
            );

            check_equal(
                overflow,
                expected_overflow,
                "Incorrect overflow value for "
                    & integer'image(input_value)
            );
        end procedure;
    begin
        test_runner_setup(runner, runner_cfg);

        while test_suite loop
            if run("Converts binary values to packed BCD") then
                check_conversion(0,    X"0000", '0');
                check_conversion(1,    X"0001", '0');
                check_conversion(9,    X"0009", '0');
                check_conversion(10,   X"0010", '0');
                check_conversion(42,   X"0042", '0');
                check_conversion(87,   X"0087", '0');
                check_conversion(99,   X"0099", '0');
                check_conversion(100,  X"0100", '0');
                check_conversion(999,  X"0999", '0');
                check_conversion(9999, X"9999", '0');
            end if;

            if run("Saturates values above the display range") then
                check_conversion(10000, X"9999", '1');
                check_conversion(65535, X"9999", '1');
            end if;
        end loop;

        test_runner_cleanup(runner);
        wait;
    end process;
end architecture;