-- Board harness test bench.
--    - Written by z5488646 for the UNSW COMP3211 Design Project, 26T2.
--
-- This test bench instantiates the actual board module. It's designed to catch out any errors in the board-specific
-- IO components, particularly since Vivado has a nasty propensity to optimize out large swathes of the design.
--
-- This is only intended to be run when the benchmark program without the co-processor is being synthesized. Ensure
-- you comment out the tests if this is not the case.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;

library vunit_lib;
context vunit_lib.vunit_context;

entity board_harness_tb is
    generic (
        runner_cfg : string
    );
end entity;

architecture tb of board_harness_tb is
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
    signal RsRx : std_logic := '1';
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
        test_runner_setup(runner, runner_cfg);

        while test_suite loop
            if run("Benchmark program runs when using the board harness module") then
                btnC <= '1';
                wait for CLOCK_PERIOD * 3;
                
                btnC <= '0';

                wait until << signal .board_harness_tb.uut.io_top_inst.core_inst.io_controller_inst.write_en : std_logic >> = '1' and << signal .board_harness_tb.uut.io_top_inst.core_inst.io_controller_inst.addr : std_logic_vector (REGISTER_WIDTH - 1 downto 0) >> = IO_SEGOUT_HI for CLOCK_PERIOD * 200000;

                wait for CLOCK_PERIOD * 2;

                check_true(seg /= "0000000", "Segment driver was all zeroes.");
            end if;
        end loop;

        test_runner_cleanup(runner);
    end process;
end architecture;