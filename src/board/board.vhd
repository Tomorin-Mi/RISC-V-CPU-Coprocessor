-- Board harness module.
--
-- This module is designed to instantiate our processor, any instances
-- of IMEM and DMEM required, and then duct-tape the various IO components
-- of the Basys3 board to the processor's ports.
--
-- TODO for now this file is stubbed to the adder unit to demonstrate usage
-- of the makefile to orchestrate using Vivado without having the bloated
-- Swing interface open. This needs to be re-written to use the processor.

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
        seg : out std_logic_vector (6 downto 0);
        dp : out std_logic;
        an : out std_logic_vector (3 downto 0);
        -- UART ports. Ignore these for now.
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
            decimal_point => dp
        );

    RsTx <= '1';
end architecture;
