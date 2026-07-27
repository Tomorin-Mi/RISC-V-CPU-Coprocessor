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
    component adder is
        port (
            i0, i1 : in std_logic;
            ic : in std_logic;
            s, co : out std_logic
        );
    end component;
begin
    adder_inst: adder port map (
        i0 => sw(0),
        i1 => sw(1),
        ic => sw(2),
        s => led(0),
        co => led(1)
    );
end architecture;
