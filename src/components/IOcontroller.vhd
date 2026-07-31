library ieee;
use ieee.std_logic_1164.all;

use work.riscv.all;
use work.implementation.all;

entity io_controller is
    port (
        clk : in std_logic;
        rst : in std_logic;
        addr : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        write_data : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        write_en : in std_logic;
        read_data : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);

        io_hit : out std_logic;
        switches : in std_logic_vector (15 downto 0);
        sevenseg_value : out std_logic_vector (15 downto 0);
        leds : out std_logic_vector (15 downto 0)
    );
end io_controller;

architecture behavioural of io_controller is
    signal sevenseg_reg : std_logic_vector (15 downto 0) := (others => '0');
    signal led_reg : std_logic_vector (15 downto 0) := (others => '0');
begin
    sevenseg_value <= sevenseg_reg;
    leds <= led_reg;

    io_hit <= '1' when (addr = IO_SEGOUT_LO or addr = IO_SEGOUT_HI
                         or addr = IO_SEGOUT_LED_LO or addr = IO_SEGOUT_LED_HI
                         or addr = IO_SEGOUT_SW_LO or addr = IO_SEGOUT_SW_HI)
              else '0';
    reads: process (addr, switches, sevenseg_reg, led_reg)
    begin
        case addr is
            when IO_SEGOUT_SW_LO =>
                read_data <= switches(7 downto 0) & X"000000";
            when IO_SEGOUT_SW_HI =>
                read_data <= switches(15 downto 8) & X"000000";
            when IO_SEGOUT_LO =>
                read_data <= sevenseg_reg(7 downto 0) & X"000000";
            when IO_SEGOUT_HI =>
                read_data <= sevenseg_reg(15 downto 8) & X"000000";
            when IO_SEGOUT_LED_LO =>
                read_data <= led_reg(7 downto 0) & X"000000";
            when IO_SEGOUT_LED_HI =>
                read_data <= led_reg(15 downto 8) & X"000000";
            when others =>
                read_data <= (others => '0');
        end case;
    end process;

    writes: process (clk, rst)
    begin
        if rst = '1' then
            sevenseg_reg <= (others => '0');
            led_reg <= (others => '0');
        elsif rising_edge(clk) then
            if (?? write_en) then
                case addr is
                    when IO_SEGOUT_LO =>
                        sevenseg_reg(7 downto 0) <= write_data(7 downto 0);
                    when IO_SEGOUT_HI =>
                        sevenseg_reg(15 downto 8) <= write_data(7 downto 0);
                    when IO_SEGOUT_LED_LO =>
                        led_reg(7 downto 0) <= write_data(7 downto 0);
                    when IO_SEGOUT_LED_HI =>
                        led_reg(15 downto 8) <= write_data(7 downto 0);
                    when others =>
                        null;
                end case;
            end if;
        end if;
    end process;
end architecture;