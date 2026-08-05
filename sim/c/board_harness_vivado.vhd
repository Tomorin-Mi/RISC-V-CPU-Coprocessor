-- Board harness test bench - Vivado version.
--    - Written by z5488646 for the UNSW COMP3211 Design Project, 26T2.
--
-- This is the exact same as board_harness, but with all VUnit calls removed to allow post-synthesis simulation in Vivado,
-- intended to allow catching certain inaccuracies in Vivado's interpretation of the spec, or weird optimizations that it
-- makes where GHDL does not.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;

entity board_harness_vivado_tb is
  -- No generic, which stops VUnit from treating this as a test bench it can run.
end entity;

architecture tb of board_harness_vivado_tb is
    component board is
        port (
            clk : in std_logic;
            btnC : in std_logic;
            btnU : in std_logic;
            btnD : in std_logic;
            sw : in std_logic_vector (15 downto 0);
            led : out std_logic_vector (15 downto 0);
            seg : out std_logic_vector (6 downto 0);
            dp : out std_logic;
            an : out std_logic_vector (3 downto 0);
            RsRx : in std_logic;
            RsTx : out std_logic
        );
    end component;

    constant CLOCK_PERIOD : time := 10 ns;

    signal clk : std_logic := '0';
    signal btnC : std_logic := '1';
    signal btnU : std_logic := '0';
    signal btnD : std_logic := '0';
    signal sw : std_logic_vector (15 downto 0) := (others => '0');
    signal led : std_logic_vector (15 downto 0);
    signal seg : std_logic_vector (6 downto 0);
    signal dp : std_logic;
    signal an : std_logic_vector (3 downto 0);
    signal RsRx : std_logic;
    signal RsTx : std_logic;
begin
    clock_proc: process begin
        loop
            wait for CLOCK_PERIOD / 2;
            clk <= not clk;
        end loop;
    end process;
    uut: board port map (
        clk => clk,
        btnC => btnC,
        btnU => btnU,
        btnD => btnD,
        sw => sw,
        led => led,
        seg => seg,
        dp => dp,
        an => an,
        RsRx => RsRx,
        RsTx => RsTx
    );

    main: process begin
        btnC <= '1';

        -- Xilinx FPGAs have a 'startup' process where for the first 100ns of a run, they assert a global setup/reset signal
        -- that initializes all memory units (including registers/flops and BRAMs) to a known value before proceeding. This
        -- is held for 100 ns before the simulation or actual run can proceed, hence we need to wait for that before we can
        -- safely de-assert the reset signal.
        wait for 100 ns;

        wait for CLOCK_PERIOD * 3;
        
        btnC <= '0';

        -- wait until << signal .board_harness_tb.uut.io_top_inst.core_inst.io_controller_inst.write_en : std_logic >> = '1' and << signal .board_harness_tb.uut.io_top_inst.core_inst.io_controller_inst.addr : std_logic_vector (REGISTER_WIDTH - 1 downto 0) >> = IO_SEGOUT_HI for CLOCK_PERIOD * 200000;

        wait for CLOCK_PERIOD * 53000;

        assert seg /= "0000000" report "Segment driver was all zeroes." severity error;
    end process;
end architecture;