--  - Written by z5531794 for the UNSW COMP3211 Design Project, 2026 T2.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
 
entity sevenseg_driver is
    generic (
        CYCLES_PER_DIGIT : positive := 25000
    );
    port (
        clk : in std_logic;
        rst : in std_logic;
        value : in std_logic_vector (15 downto 0);
        anode : out std_logic_vector (3 downto 0);
        segment : out std_logic_vector (6 downto 0)
    );
end sevenseg_driver;
 
architecture behavioural of sevenseg_driver is
    signal scan_counter : natural range 0 to CYCLES_PER_DIGIT - 1 := 0;
    signal digit_select : natural range 0 to 3 := 0;

    function hex_to_segment(
        hex : std_logic_vector(3 downto 0)
    ) return std_logic_vector is
    begin
        case hex is
            when "0000" => return "0000001"; -- 0
            when "0001" => return "1001111"; -- 1
            when "0010" => return "0010010"; -- 2
            when "0011" => return "0000110"; -- 3
            when "0100" => return "1001100"; -- 4
            when "0101" => return "0100100"; -- 5
            when "0110" => return "0100000"; -- 6
            when "0111" => return "0001111"; -- 7
            when "1000" => return "0000000"; -- 8
            when "1001" => return "0000100"; -- 9
            when "1010" => return "0001000"; -- A
            when "1011" => return "1100000"; -- b
            when "1100" => return "0110001"; -- C
            when "1101" => return "1000010"; -- d
            when "1110" => return "0110000"; -- E
            when "1111" => return "0111000"; -- F
            when others => return "1111111"; -- off
        end case;
    end function;
begin
    scan: process(clk, rst)
    begin
        if rst = '1' then
            scan_counter <= 0;
            digit_select <= 0;

        elsif rising_edge(clk) then
            if scan_counter = CYCLES_PER_DIGIT - 1 then
                scan_counter <= 0;

                if digit_select = 3 then
                    digit_select <= 0;
                else
                    digit_select <= digit_select + 1;
                end if;
            else
                scan_counter <= scan_counter + 1;
            end if;
        end if;
    end process;

    display_mux: process(all)
    variable nibble : std_logic_vector(3 downto 0);
    begin
        anode <= "1111";
        nibble := "0000";
        case digit_select is
            when 0 =>
                anode <= "1110";
                nibble := value(3 downto 0);
            when 1 =>
                anode <= "1101";
                nibble := value(7 downto 4);
            when 2 =>
                anode <= "1011";
                nibble := value(11 downto 8);
            when 3 =>
                anode <= "0111";
                nibble := value(15 downto 12);
        end case;
        segment <= hex_to_segment(nibble);
    end process;
end architecture;