library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;
use work.sensor_benchmark_program.all;

library vunit_lib;
context vunit_lib.vunit_context;

entity program_rom_tb is
    generic (runner_cfg : string);
end entity;

architecture tb of program_rom_tb is
    signal instr_addr : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := RESET_VECTOR;
    signal instr_data : std_logic_vector(INSTRUCTION_WIDTH - 1 downto 0);
    signal instr_valid : std_logic;
    signal data_addr : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := RESET_VECTOR;
    signal data_read_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal data_valid : std_logic;

    function image_address(offset : natural) return std_logic_vector is
    begin
        return std_logic_vector(
            unsigned(RESET_VECTOR) + to_unsigned(offset, REGISTER_WIDTH));
    end function;
begin
    dut: entity work.program_rom
        port map (
            instr_addr => instr_addr,
            instr_data => instr_data,
            instr_valid => instr_valid,
            data_addr => data_addr,
            data_read_data => data_read_data,
            data_valid => data_valid
        );

    main: process
        variable last_offset : natural;
    begin
        test_runner_setup(runner, runner_cfg);

        while test_suite loop
            if run("Instruction fetch reconstructs little-endian words") then
                instr_addr <= RESET_VECTOR;
                wait for 1 ns;
                check_equal(instr_valid, '1');
                check_equal(instr_data, std_logic_vector'(X"C0000137"));

            elsif run("CPU data port puts addressed ROM byte in the MSB lane") then
                data_addr <= RESET_VECTOR;
                wait for 1 ns;
                check_equal(data_valid, '1');
                check_equal(data_read_data, std_logic_vector'(X"370100C0"));

            elsif run("Last program byte is readable and outside addresses are invalid") then
                last_offset := SENSOR_BENCHMARK_IMAGE'length - 1;
                data_addr <= image_address(last_offset);
                wait for 1 ns;
                check_equal(data_valid, '1');
                check_equal(
                    data_read_data(31 downto 24),
                    SENSOR_BENCHMARK_IMAGE(last_offset));

                data_addr <= image_address(SENSOR_BENCHMARK_IMAGE'length);
                instr_addr <= image_address(SENSOR_BENCHMARK_IMAGE'length);
                wait for 1 ns;
                check_equal(data_valid, '0');
                check_equal(instr_valid, '0');
            end if;
        end loop;

        test_runner_cleanup(runner);
    end process;
end architecture;
