-- Dual-read-port program ROM for instruction fetch and constant-data loads.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;
use work.sensor_benchmark_program.all;

entity program_rom is
    port (
        instr_addr : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        instr_data : out std_logic_vector(INSTRUCTION_WIDTH - 1 downto 0);
        instr_valid : out std_logic;

        data_addr : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        data_read_data : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        data_valid : out std_logic
    );
end entity;

architecture rtl of program_rom is
    function address_in_image(
        addr : std_logic_vector(REGISTER_WIDTH - 1 downto 0)
    ) return boolean is
        variable address_u : unsigned(REGISTER_WIDTH - 1 downto 0);
        variable start_u : unsigned(REGISTER_WIDTH - 1 downto 0);
    begin
        if is_x(addr) then
            return false;
        end if;

        address_u := unsigned(addr);
        start_u := unsigned(RESET_VECTOR);
        return address_u >= start_u and
               address_u < start_u +
                   to_unsigned(SENSOR_BENCHMARK_IMAGE'length, REGISTER_WIDTH);
    end function;

    function byte_at(
        addr : std_logic_vector(REGISTER_WIDTH - 1 downto 0)
    ) return std_logic_vector is
    begin
        if address_in_image(addr) then
            return SENSOR_BENCHMARK_IMAGE(
                to_integer(unsigned(addr) - unsigned(RESET_VECTOR)));
        end if;
        return X"00";
    end function;
begin
    instruction_read: process(instr_addr)
        variable address_u : unsigned(REGISTER_WIDTH - 1 downto 0);
    begin
        address_u := unsigned(instr_addr);

        -- RISC-V instructions are little-endian in the byte image.
        instr_data <=
            byte_at(std_logic_vector(address_u + 3)) &
            byte_at(std_logic_vector(address_u + 2)) &
            byte_at(std_logic_vector(address_u + 1)) &
            byte_at(std_logic_vector(address_u));

        if address_in_image(instr_addr) then
            if to_integer(address_u - unsigned(RESET_VECTOR)) <=
               SENSOR_BENCHMARK_IMAGE'length - 4 then
                instr_valid <= '1';
            else
                instr_valid <= '0';
            end if;
        else
            instr_valid <= '0';
        end if;
    end process;

    data_read: process(data_addr)
        variable address_u : unsigned(REGISTER_WIDTH - 1 downto 0);
    begin
        address_u := unsigned(data_addr);

        -- The CPU memory stage expects the addressed byte in the MSB lane.
        data_read_data <=
            byte_at(std_logic_vector(address_u)) &
            byte_at(std_logic_vector(address_u + 1)) &
            byte_at(std_logic_vector(address_u + 2)) &
            byte_at(std_logic_vector(address_u + 3));

        if address_in_image(data_addr) then
            data_valid <= '1';
        else
            data_valid <= '0';
        end if;
    end process;
end architecture;
