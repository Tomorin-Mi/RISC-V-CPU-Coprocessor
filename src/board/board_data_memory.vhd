-- BRAM data memory for synthesis to a Basys3 Artix 7.
--   - Written by z5488646 for the UNSW COMP3211 Design Project, 26T2.
--
-- Since we want one-cycle latencies for memory operations, we have to use
-- interleaved memory here, where memory is divided into four equally sized
-- banks, with reads and writes fanning out to each. The result is that we
-- still have byte-level resolution, but can pull a variable number of them
-- out each operation.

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

    constant BANK_SIZE : positive := memory_size / 4;

    type bank_array_t is array (0 to BANK_SIZE - 1) of std_logic_vector (7 downto 0);

    -- Two four-element arrays are used to reference each bank.
    type bank_addr_arr_t is array (0 to 3) of std_logic_vector (REGISTER_WIDTH - 3 downto 0);
    type bank_data_arr_t is array (0 to 3) of std_logic_vector (7 downto 0);
    type bank_we_arr_t is array (0 to 3) of boolean;

    signal bank_addrs : bank_addr_arr_t;
    signal bank_data : bank_data_arr_t;
    signal bank_write_data : bank_data_arr_t;
    signal bank_we : bank_we_arr_t;

    signal bank_base_addr : unsigned (REGISTER_WIDTH - 3 downto 0);
    signal offset : natural range 0 to 3;

    signal within_range : boolean;
begin
    dmem_banks: for i in 0 to 3 generate
        signal bank : bank_array_t := (others => (others => '0'));
        attribute ram_style of bank : signal is "block";
    begin
        dmem_proc: process (all) begin
            if rising_edge(clk) then
                if bank_we(i) then
                    bank(to_integer(unsigned(bank_addrs(i)))) <= bank_write_data(i);
                end if;

                assert false report "DMEM indexing bank " & to_string(i) & " at index " & to_string(bank_addrs(i)) & ", Given " & to_string(addr) & " and validity " & to_string(within_range) severity warning;

                if within_range then
                    bank_data(i) <= bank(to_integer(unsigned(bank_addrs(i))));
                else
                    bank_data(i) <= (others => '0');
                end if;
            end if;
        end process;
    end generate;

    bank_base_addr <= ("0000" & unsigned(addr(REGISTER_WIDTH - 5 downto 2)));
    offset <= to_integer(unsigned(addr(1 downto 0)));
    -- The final valid byte is MEMORY_START + memory_size - 1. Check the
    -- complete transfer using an exclusive upper bound; accepting the exact
    -- end address previously produced a BRAM bank index one past its limit.
    within_range <= unsigned(MEMORY_START) <= unsigned(addr) and
        unsigned(addr) + (write_width - 1) < (unsigned(MEMORY_START) + memory_size);

    read_data_valid <= '1' when within_range else '0';

    -- Work out which bank to send what byte to.
    bank_proc: process (all)
        variable input_slot : natural range 0 to 3;
    begin
        for i in 0 to 3 loop
            input_slot := (i - offset + 4) mod 4;
            if input_slot < write_width then
                bank_we(i) <= input_slot < write_width and write_en = '1' and within_range;
                bank_write_data(i) <= write_data(8 * (write_width - 1 - input_slot) + 7 downto 8 * (write_width - 1 - input_slot));
            else
                bank_we(i) <= false;
                bank_write_data(i) <= (others => '0');
            end if;

            if i >= offset and within_range then
                bank_addrs(i) <= std_logic_vector(bank_base_addr);
            else
                bank_addrs(i) <= std_logic_vector(bank_base_addr + 1);
            end if;
        end loop;
    end process;

    -- Stitch the data back together from the banks.
    debank_proc: process (all)
        variable bank : natural range 0 to 3;
    begin
        for i in 0 to 3 loop
            bank := (i + offset) mod 4;
            read_data(8*(3 - i) + 7 downto 8*(3 - i)) <= bank_data(bank);
        end loop;
    end process;
end architecture;
