-- Written by z5531794 for the UNSW COMP3211 Design Project, 2026 T2.

library ieee;
use ieee.std_logic_1164.all;

library vunit_lib;
context vunit_lib.vunit_context;

use work.riscv.all;
use work.implementation.all;

entity io_controller_tb is
    generic (
        runner_cfg : string
    );
end entity;

architecture tb of io_controller_tb is
    constant CLOCK_PERIOD : time := 10 ns;

    type address_array_t is array (natural range <>) of
        std_logic_vector(REGISTER_WIDTH - 1 downto 0);

    constant IO_ADDRESSES : address_array_t := (
        IO_SEGOUT_LO,
        IO_SEGOUT_HI,
        IO_SEGOUT_LED_LO,
        IO_SEGOUT_LED_HI,
        IO_SEGOUT_SW_LO,
        IO_SEGOUT_SW_HI
    );

    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal addr : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := (others => '0');
    signal write_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := (others => '0');
    signal write_en : std_logic := '0';
    signal read_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal io_hit : std_logic;
    signal switches : std_logic_vector(15 downto 0) := (others => '0');
    signal sevenseg_value : std_logic_vector(15 downto 0);
    signal leds : std_logic_vector(15 downto 0);
begin
    clock_proc: process
    begin
        loop
            wait for CLOCK_PERIOD / 2;
            clk <= not clk;
        end loop;
    end process;

    uut: entity work.io_controller
        port map (
            clk => clk,
            rst => rst,
            addr => addr,
            write_data => write_data,
            write_en => write_en,
            read_data => read_data,
            op_width => 1,
            read_en => '1',
            io_hit => io_hit,
            switches => switches,
            sevenseg_value => sevenseg_value,
            leds => leds,
            uart_rx => '1',
            uart_tx => open,
            coproc_busy => '0'
        );

    test_main: process
        procedure reset_uut is
        begin
            write_en <= '0';
            rst <= '1';
            wait for 1 ns;
            rst <= '0';
            wait until falling_edge(clk);
        end procedure;

        procedure write_byte (
            constant target : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
            constant value : std_logic_vector(7 downto 0)
        ) is
        begin
            wait until falling_edge(clk);
            addr <= target;
            write_data <= X"000000" & value;
            write_en <= '1';

            wait until rising_edge(clk);
            wait for 1 ps;
            write_en <= '0';
        end procedure;
    
    begin
        test_runner_setup(runner, runner_cfg);
        while test_suite loop
            if run("Reset clears output registers") then
                reset_uut;
                write_byte(IO_SEGOUT_LO, X"34");
                write_byte(IO_SEGOUT_HI, X"12");
                write_byte(IO_SEGOUT_LED_LO, X"CD");
                write_byte(IO_SEGOUT_LED_HI, X"AB");
                check_equal(sevenseg_value, std_logic_vector'(X"1234"), "Seven-segment setup write failed");
                check_equal(leds, std_logic_vector'(X"ABCD"), "LED setup write failed");

                rst <= '1';
                wait for 1 ns;
                check_equal(sevenseg_value, std_logic_vector'(X"0000"), "Reset did not clear seven-segment reg");
                check_equal(leds, std_logic_vector'(X"0000"), "Reset did not clear LED reg");

            elsif run("Writes low and high output bytes independently") then
                reset_uut;

                write_byte(IO_SEGOUT_LO, X"34");
                check_equal(sevenseg_value, std_logic_vector'(X"0034"), "Low seven-segment byte was written incorrectly");

                write_byte(IO_SEGOUT_HI, X"12");
                check_equal(sevenseg_value, std_logic_vector'(X"1234"), "High seven-segment byte was written incorrectly");

                write_byte(IO_SEGOUT_LED_LO, X"CD");
                check_equal(leds, std_logic_vector'(X"00CD"), "Low LED byte was written incorrectly");

                write_byte(IO_SEGOUT_LED_HI, X"AB");
                check_equal(leds, std_logic_vector'(X"ABCD"), "High LED byte was written incorrectly");

            elsif run("Returns switch and register bytes in the memory bus lane") then
                reset_uut;
                switches <= X"A5C3";

                write_byte(IO_SEGOUT_LO, X"34");
                write_byte(IO_SEGOUT_HI, X"12");
                write_byte(IO_SEGOUT_LED_LO, X"CD");
                write_byte(IO_SEGOUT_LED_HI, X"AB");

                addr <= IO_SEGOUT_SW_LO;
                wait for 1 ns;
                check_equal(read_data, std_logic_vector'(X"C3000000"), "Switch low byte was in the wrong bus lane");

                addr <= IO_SEGOUT_SW_HI;
                wait for 1 ns;
                check_equal(read_data, std_logic_vector'(X"A5000000"), "Switch high byte was in the wrong bus lane");

                -- Reading from write-only registers returns zero. Ideally if Zicsr were done it would cause an address
                -- exception, but in our case we'll have it harmlessly fail by returning zero and make it the 
                -- programmer's problem.
                addr <= IO_SEGOUT_LO;
                wait for 1 ns;
                check_equal(read_data, std_logic_vector'(X"00000000"), "Seven-segment low-byte readback was incorrect");

                addr <= IO_SEGOUT_HI;
                wait for 1 ns;
                check_equal(read_data, std_logic_vector'(X"00000000"), "Seven-segment high-byte readback was incorrect");

                addr <= IO_SEGOUT_LED_LO;
                wait for 1 ns;
                check_equal(read_data, std_logic_vector'(X"00000000"), "LED low-byte readback was incorrect");

                addr <= IO_SEGOUT_LED_HI;
                wait for 1 ns;
                check_equal(read_data, std_logic_vector'(X"00000000"), "LED high-byte readback was incorrect");

            elsif run("Decodes exactly the six implemented I/O addresses") then
                reset_uut;

                for i in IO_ADDRESSES'range loop
                    addr <= IO_ADDRESSES(i);
                    wait for 1 ns;
                    check_equal(io_hit, '1', "A defined I/O address did not assert io_hit");
                end loop;

                addr <= IO_BASE;
                wait for 1 ns;
                check_equal(io_hit, '0', "The unused I/O base address asserted io_hit");
                check_equal(read_data, std_logic_vector'(X"00000000"), "Unused I/O base address returned non-zero data");

                addr <= X"00004007";
                wait for 1 ns;
                check_equal(io_hit, '0', "Address immediately above the register block asserted io_hit");
                check_equal(read_data, std_logic_vector'(X"00000000"), "Invalid I/O address returned non-zero data");

                addr <= X"F0000000";
                wait for 1 ns;
                check_equal(io_hit, '0', "A normal memory address asserted io_hit");

            elsif run("Writes require enable writable address and rising edge") then
                reset_uut;

                wait until falling_edge(clk);
                addr <= IO_SEGOUT_LED_LO;
                write_data <= X"0000005A";
                write_en <= '1';
                wait for 1 ns;
                check_equal(leds, std_logic_vector'(X"0000"), "LED changed before the rising edge");

                wait until rising_edge(clk);
                wait for 1 ps;
                check_equal(leds, std_logic_vector'(X"005A"), "Enabled write did not take effect on the rising edge");

                write_en <= '0';
                write_data <= X"000000A5";
                wait until rising_edge(clk);
                wait for 1 ps;
                check_equal(leds, std_logic_vector'(X"005A"), "LED changed while write_en was low");

                write_byte(IO_SEGOUT_SW_LO, X"FF");
                check_equal(leds, std_logic_vector'(X"005A"), "Write to switch address modified LED state");
                check_equal(sevenseg_value, std_logic_vector'(X"0000"), "Write to switch address modified display state");

                write_byte(X"00004007", X"FF");
                check_equal(leds, std_logic_vector'(X"005A"), "Write to invalid address modified LED state");
                check_equal(sevenseg_value, std_logic_vector'(X"0000"), "Write to invalid address modified display state");
            end if;
        end loop;

        test_runner_cleanup(runner);
        wait;
    end process;
end architecture;
