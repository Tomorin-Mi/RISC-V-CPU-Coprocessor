-- Combinational/LUT instruction memory for synthesis to a Basys3 Artix 7.
--   - Written by z5488646 for the UNSW COMP3211 Design Project, 26T2.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;
use work.assignment.all;

entity board_data_memory is
    generic (
        memory_size : positive
    );
    port (
        clk : in std_logic;
        rst : in std_logic;
        addr : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        read_data : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        read_data_valid : out std_logic;
        write_data : in std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0);
        write_en : in std_logic;
        write_width : in natural range 1 to 4
    );
end entity;

architecture behavioural of board_data_memory is
    attribute ram_style : string;

    type data_mem_arr_t is array (0 to memory_size - 1) of std_logic_vector(7 downto 0);

    signal data_mem_arr : data_mem_arr_t;
    attribute ram_style of data_mem_arr : signal is "block";
begin
    -- This has to be a particular shape to avoid Vivado whinging about that attribute.
    dmem_proc: process (clk, rst, addr, write_en, write_data)
        variable valid : boolean;
        variable aligned : boolean;
    begin
        valid := (unsigned(MEMORY_START) <= unsigned(addr)) and unsigned(addr) - unsigned(MEMORY_START) < memory_size - 1;
        
        -- Alignment check. Since we're taking that in as a natural number, we can helpfully
        -- just use it as a bit mask.
        aligned := (write_width = 1) or (write_width = 2 and addr(0) = '0') or (write_width = 4 and addr(1 downto 0) = "00");

        -- R/W has to be clocked for BRAMs to be inferrable.

        if rising_edge(clk) then
            -- Reads.
            if (?? rst) then
                read_data <= (others => '0');
                -- Reading while the reset signal is high is not valid.
                read_data_valid <= '0';
            elsif valid then
                read_data(31 downto 24) <= data_mem_arr(to_integer(unsigned(addr(REGISTER_WIDTH - 5 downto 0)) + 0));
                read_data(23 downto 16) <= data_mem_arr(to_integer(unsigned(addr(REGISTER_WIDTH - 5 downto 0)) + 1));
                read_data(15 downto 8) <= data_mem_arr(to_integer(unsigned(addr(REGISTER_WIDTH - 5 downto 0)) + 2));
                read_data(7 downto 0) <= data_mem_arr(to_integer(unsigned(addr(REGISTER_WIDTH - 5 downto 0)) + 3));
                read_data_valid <= '1';
            else
                read_data <= (others => '0');
                read_data_valid <= '0';
            end if;

            -- Writes and resets.
            if rst = '1' then
                data_mem_arr <= (others => (others => '0'));
            elsif rising_edge(clk) and write_en = '1' then
                if aligned then
                    case write_width is
                        when 4 =>
                            data_mem_arr(to_integer(unsigned(addr(REGISTER_WIDTH - 5 downto 0)) + 0)) <= write_data(31 downto 24);
                            data_mem_arr(to_integer(unsigned(addr(REGISTER_WIDTH - 5 downto 0)) + 1)) <= write_data(23 downto 16);
                            data_mem_arr(to_integer(unsigned(addr(REGISTER_WIDTH - 5 downto 0)) + 2)) <= write_data(15 downto 8);
                            data_mem_arr(to_integer(unsigned(addr(REGISTER_WIDTH - 5 downto 0)) + 3)) <= write_data(7 downto 0);
                        when 2 =>
                            data_mem_arr(to_integer(unsigned(addr(REGISTER_WIDTH - 5 downto 0)) + 0)) <= write_data(15 downto 8);
                            data_mem_arr(to_integer(unsigned(addr(REGISTER_WIDTH - 5 downto 0)) + 1)) <= write_data(7 downto 0);
                        when 1 =>
                            data_mem_arr(to_integer(unsigned(addr(REGISTER_WIDTH - 5 downto 0)) + 0)) <= write_data(7 downto 0);
                        when others =>
                            report "Emulated data memory encountered an invalid alignment value. This shouldn't be possible!" severity error;
                    end case;
                else
                    assert false report "Misaligned write! Offending address: " & to_hstring(unsigned(addr)) severity warning;
                end if;
            end if;
        end if;
    end process;
end architecture;
