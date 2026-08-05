-- Board harness module.
--
-- This module mostly serves to map the names of signals as defined in the constraints
-- file to the ones in the top-level entity, without actually altering the constraints
-- file. It also serves as the top-level entity in the makefile-directed build process.

library ieee;
use ieee.std_logic_1164.all;

entity board is
    port (
        -- Clock.
        clk : in std_logic;
        -- Miscellaneous IO.
        btnC : in std_logic;
        btnU : in std_logic;
        btnD : in std_logic;
        sw : in std_logic_vector (15 downto 0);
        led : out std_logic_vector (15 downto 0);
        -- 7-Segment display.
        seg : out std_logic_vector (0 to 6);
        dp : out std_logic;
        an : out std_logic_vector (3 downto 0);
        RsRx : in std_logic;
        RsTx : out std_logic
    );
end entity;

architecture structural of board is
begin
    io_top_inst: entity work.basys3_top
        port map (
            clk => clk,

            reset_button => btnC,
            run_button => btnU,
            step_button => btnD,

            switches => sw,
            leds => led,

            anode => an,
            segment => seg,
            decimal_point => dp,

            uart_rx => RsRx,
            uart_tx => RsTx
        );
end architecture;
