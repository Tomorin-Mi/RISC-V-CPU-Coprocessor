-- Testbench for the FIFO entity used by the UART (and maybe other IO) devices.
--   - Written by z5488646 for the UNSW COMP3211 Design Project, 26T2.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library vunit_lib;
context vunit_lib.vunit_context;

entity fifo_tb is
    generic (
        runner_cfg : string
    );
end entity;

architecture tb of fifo_tb is
    component fifo is
        generic (
            elem_len : positive;
            queue_len : positive
        );
        port (
            clk : in std_logic;
            rst : in std_logic;
            in_data : in std_logic_vector (elem_len - 1 downto 0);
            out_data : out std_logic_vector (elem_len - 1 downto 0);
            full : out std_logic;
            empty : out std_logic;
            out_shift_en : in std_logic;
            in_shift_en : in std_logic
        );
    end component;

    constant CLOCK_PERIOD : time := 10 ns;

    signal clk : std_logic := '0';
    signal rst : std_logic;
    signal in_data : std_logic_vector (7 downto 0);
    signal out_data : std_logic_vector (7 downto 0);
    signal full : std_logic;
    signal empty : std_logic;
    signal out_shift_en : std_logic;
    signal in_shift_en : std_logic;
begin
    uut : fifo generic map (
        elem_len => 8,
        queue_len => 16
    ) port map (
        clk => clk,
        rst => rst,
        in_data => in_data,
        out_data => out_data,
        full => full,
        empty => empty,
        out_shift_en => out_shift_en,
        in_shift_en => in_shift_en
    );

    cloc_proc: process begin
        loop
            wait for CLOCK_PERIOD / 2;
            clk <= not clk;
        end loop;
    end process;

    test_proc: process begin
        test_runner_setup(runner, runner_cfg);

        while test_suite loop
            if run("FIFO enqueues and dequeues elements in correct order") then
                in_data <= (others => '0');
                out_shift_en <= '0';
                in_shift_en <= '0';
                rst <= '1';

                wait until falling_edge(clk);
                wait for 1 ps;

                rst <= '0';
                in_shift_en <= '1';
                in_data <= "00000001";

                wait until falling_edge(clk);
                wait for 1 ps;

                in_data <= "00000010";

                wait until falling_edge(clk);
                wait for 1 ps;

                in_data <= "00000011";

                wait until falling_edge(clk);
                wait for 1 ps;

                in_data <= "00000100";

                wait until falling_edge(clk);
                wait for 1 ps;

                in_shift_en <= '0';

                check_equal(
                    unsigned(out_data),
                    1,
                    "Mismatch on initial data. FIFO did not latch data correctly."
                );

                out_shift_en <= '1';

                wait until falling_edge(clk);
                wait for 1 ps;

                check_equal(
                    unsigned(out_data),
                    2,
                    "Mismatch on second byte. FIFO did not latch data correctly."
                );

                wait until falling_edge(clk);
                wait for 1 ps;

                check_equal(
                    unsigned(out_data),
                    3,
                    "Mismatch on second byte. FIFO did not latch data correctly."
                );

                wait until falling_edge(clk);
                wait for 1 ps;

                check_equal(
                    unsigned(out_data),
                    4,
                    "Mismatch on second byte. FIFO did not latch data correctly."
                );
            end if;
        end loop;

        test_runner_cleanup(runner);
    end process;
end architecture;