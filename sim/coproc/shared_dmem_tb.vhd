library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;
use work.assignment.all;

library vunit_lib;
context vunit_lib.vunit_context;

entity shared_dmem_tb is
    generic (runner_cfg : string);
end entity;

architecture tb of shared_dmem_tb is
    constant CLOCK_PERIOD : time := 10 ns;
    constant STATUS_OFFSET : natural := to_integer(unsigned(COPROC_STATUS_ADDR)-unsigned(MEMORY_START));

    signal clk : std_logic := '0';
    signal cpu_addr : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := MEMORY_START;
    signal cpu_read_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal cpu_valid : std_logic;
    signal cpu_write_en : std_logic := '0';
    signal cpu_write_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := (others => '0');
    signal cpu_write_width : natural range 1 to 4 := 1;
    signal coproc_addr : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := MEMORY_START;
    signal coproc_read_data : std_logic_vector(7 downto 0);
    signal coproc_write_en : std_logic := '0';
    signal coproc_write_data : std_logic_vector(7 downto 0) := (others => '0');

    function address_of(offset : natural) return std_logic_vector is
    begin
        return std_logic_vector(
            unsigned(MEMORY_START) + to_unsigned(offset, REGISTER_WIDTH));
    end function;
begin
    clk <= not clk after CLOCK_PERIOD / 2;

    dut: entity work.shared_dmem
        port map (
            clk => clk,
            cpu_addr => cpu_addr,
            cpu_read_data => cpu_read_data,
            cpu_valid => cpu_valid,
            cpu_write_en => cpu_write_en,
            cpu_write_data => cpu_write_data,
            cpu_write_width => cpu_write_width,
            coproc_addr => coproc_addr,
            coproc_read_data => coproc_read_data,
            coproc_write_en => coproc_write_en,
            coproc_write_data => coproc_write_data
        );

    main: process
        procedure cpu_write(
            offset : natural;
            value : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
            width : natural
        ) is
        begin
            cpu_addr <= address_of(offset);
            cpu_write_data <= value;
            cpu_write_width <= width;
            cpu_write_en <= '1';
            wait until rising_edge(clk);
            cpu_write_en <= '0';
            wait for 1 ns;
        end procedure;

        procedure coproc_write(offset : natural; value : std_logic_vector(7 downto 0)) is
        begin
            coproc_addr <= address_of(offset);
            coproc_write_data <= value;
            coproc_write_en <= '1';
            wait until rising_edge(clk);
            coproc_write_en <= '0';
            wait for 1 ns;
        end procedure;
    begin
        test_runner_setup(runner, runner_cfg);

        while test_suite loop
            if run("CPU writes are visible byte-for-byte to coprocessor") then
                cpu_write(16#20#, X"44332211", 4);

                for i in 0 to 3 loop
                    coproc_addr <= address_of(16#20# + i);
                    wait for 1 ns;
                    case i is
                        when 0 => check_equal(coproc_read_data, std_logic_vector'(X"44"));
                        when 1 => check_equal(coproc_read_data, std_logic_vector'(X"33"));
                        when 2 => check_equal(coproc_read_data, std_logic_vector'(X"22"));
                        when others => check_equal(coproc_read_data, std_logic_vector'(X"11"));
                    end case;
                end loop;

            elsif run("Coprocessor writes are visible in the CPU read lane") then
                coproc_write(16#30#, X"A5");
                cpu_addr <= address_of(16#30#);
                wait for 1 ns;
                check_equal(cpu_valid, '1');
                check_equal(cpu_read_data(31 downto 24), std_logic_vector'(X"A5"));

            elsif run("Completion status address is inside shared DMEM") then
                coproc_write(STATUS_OFFSET,X"01");
                cpu_addr <= COPROC_STATUS_ADDR;
                wait for 1 ns;
                check_equal(cpu_valid, '1');
                check_equal(cpu_read_data(31 downto 24), std_logic_vector'(X"01"));

            elsif run("Non-conflicting CPU and coprocessor writes share one clock") then
                cpu_addr <= address_of(16#40#);
                cpu_write_data <= X"0000005A";
                cpu_write_width <= 1;
                cpu_write_en <= '1';
                coproc_addr <= address_of(16#41#);
                coproc_write_data <= X"C3";
                coproc_write_en <= '1';
                wait until rising_edge(clk);
                cpu_write_en <= '0';
                coproc_write_en <= '0';
                wait for 1 ns;

                cpu_addr <= address_of(16#40#);
                wait for 1 ns;
                check_equal(cpu_read_data(31 downto 24), std_logic_vector'(X"5A"));
                coproc_addr <= address_of(16#41#);
                wait for 1 ns;
                check_equal(coproc_read_data, std_logic_vector'(X"C3"));
            end if;
        end loop;

        test_runner_cleanup(runner);
    end process;
end architecture;
