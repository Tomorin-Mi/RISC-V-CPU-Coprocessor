-- Converts a 16-bit unsigned binary value to four packed BCD digits.
-- Written by z5535409 for the UNSW COMP3211 Design Project, 2026 T2.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity binary_to_bcd is
    port (
        binary_value : in std_logic_vector(15 downto 0);
        bcd_value : out std_logic_vector(15 downto 0);
        overflow : out std_logic
    );
end entity;

architecture rtl of binary_to_bcd is
begin
    convert: process(all)
        variable shift_register : unsigned(31 downto 0);
        variable digit_low : natural;
        variable digit_high : natural;

    begin
        if unsigned (binary_value) > to_unsigned(9999, 16) then
            bcd_value <= X"9999";
            overflow <= '1';

        else
            shift_register := (others => '0');
            shift_register(15 downto 0) := unsigned(binary_value);

            for shift_bit in 0 to 15 loop
                for digit_index in 0 to 3 loop
                    digit_low := 16 + digit_index * 4;
                    digit_high := digit_low + 3;

                    if shift_register(digit_high downto digit_low) >= to_unsigned(5,4) then
                        shift_register(digit_high downto digit_low) := shift_register(digit_high downto digit_low) + to_unsigned(3,4);
                    end if;
                end loop;

                shift_register := shift_left(shift_register, 1);
            end loop;

            bcd_value <= std_logic_vector(shift_register(31 downto 16));
            overflow <= '0';

        end if;
    end process;
end architecture;