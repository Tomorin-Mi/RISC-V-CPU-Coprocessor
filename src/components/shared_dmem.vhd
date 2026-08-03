-- Zero-wait shared data memory used by the CPU and coprocessor.
--
-- The assignment explicitly allows software to prevent contention, so both
-- ports are visible concurrently and a same-byte write collision is treated as
-- a design error in simulation.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;

entity shared_dmem is
    generic (
        SIZE_BYTES : positive := MEMORY_SIZE
    );
    port (
        clk : in std_logic;

        cpu_addr : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        cpu_read_data : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        cpu_valid : out std_logic;
        cpu_write_en : in std_logic;
        cpu_write_data : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        cpu_write_width : in natural range 1 to 4;

        coproc_addr : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        coproc_read_data : out std_logic_vector (7 downto 0);
        coproc_write_en : in std_logic;
        coproc_write_data : in std_logic_vector (7 downto 0)
    );
end entity;

architecture rtl of shared_dmem is
    type byte_array_t is array (0 to SIZE_BYTES - 1) of std_logic_vector(7 downto 0);
    signal bytes : byte_array_t := (others => (others => '0'));

    function in_range(addr : std_logic_vector) return boolean is
        variable address_u : unsigned(REGISTER_WIDTH - 1 downto 0);
        variable start_u : unsigned(REGISTER_WIDTH - 1 downto 0);
    begin
        if is_x(addr) then
            return false;
        end if;

        address_u := unsigned(addr);
        start_u := unsigned(MEMORY_START);
        return address_u >= start_u and
               address_u < start_u + to_unsigned(SIZE_BYTES, REGISTER_WIDTH);
    end function;

    function offset_of(addr : std_logic_vector) return natural is
    begin
        return to_integer(unsigned(addr) - unsigned(MEMORY_START));
    end function;
begin
    cpu_read: process (cpu_addr, bytes)
        variable value : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        variable base : natural;
    begin
        value := (others => '0');
        cpu_valid <= '0';

        if in_range(cpu_addr) then
            base := offset_of(cpu_addr);
            cpu_valid <= '1';

            -- The CPU memory stage expects the addressed byte in the most
            -- significant lane, followed by subsequent addresses.
            for i in 0 to 3 loop
                if base + i < SIZE_BYTES then
                    value(31 - i * 8 downto 24 - i * 8) := bytes(base + i);
                end if;
            end loop;
        end if;

        cpu_read_data <= value;
    end process;

    coproc_read: process (coproc_addr, bytes)
    begin
        if in_range(coproc_addr) then
            coproc_read_data <= bytes(offset_of(coproc_addr));
        else
            coproc_read_data <= (others => '0');
        end if;
    end process;

    writes: process (clk)
        variable cpu_offset : natural;
        variable coproc_offset : natural;
        variable collision : boolean;
    begin
        if rising_edge(clk) then
            collision := false;

            if cpu_write_en = '1' then
                assert in_range(cpu_addr)
                    report "CPU attempted to write outside shared DMEM"
                    severity failure;

                if in_range(cpu_addr) then
                    cpu_offset := offset_of(cpu_addr);
                    assert cpu_offset + cpu_write_width <= SIZE_BYTES
                        report "CPU write crossed the end of shared DMEM"
                        severity failure;
                    assert cpu_write_width = 1 or
                           (cpu_write_width = 2 and cpu_addr(0) = '0') or
                           (cpu_write_width = 4 and cpu_addr(1 downto 0) = "00")
                        report "CPU attempted a misaligned shared-DMEM write"
                        severity failure;

                    case cpu_write_width is
                        when 4 =>
                            bytes(cpu_offset)     <= cpu_write_data(31 downto 24);
                            bytes(cpu_offset + 1) <= cpu_write_data(23 downto 16);
                            bytes(cpu_offset + 2) <= cpu_write_data(15 downto 8);
                            bytes(cpu_offset + 3) <= cpu_write_data(7 downto 0);
                        when 2 =>
                            bytes(cpu_offset)     <= cpu_write_data(15 downto 8);
                            bytes(cpu_offset + 1) <= cpu_write_data(7 downto 0);
                        when 1 =>
                            bytes(cpu_offset) <= cpu_write_data(7 downto 0);
                        when others =>
                            null;
                    end case;
                end if;
            end if;

            if coproc_write_en = '1' then
                assert in_range(coproc_addr)
                    report "Coprocessor attempted to write outside shared DMEM"
                    severity failure;

                if in_range(coproc_addr) then
                    coproc_offset := offset_of(coproc_addr);

                    if cpu_write_en = '1' and in_range(cpu_addr) then
                        cpu_offset := offset_of(cpu_addr);
                        collision := coproc_offset >= cpu_offset and
                                     coproc_offset < cpu_offset + cpu_write_width;
                    end if;

                    assert not collision
                        report "CPU/coprocessor same-byte DMEM write collision"
                        severity failure;

                    bytes(coproc_offset) <= coproc_write_data;
                end if;
            end if;
        end if;
    end process;
end architecture;
