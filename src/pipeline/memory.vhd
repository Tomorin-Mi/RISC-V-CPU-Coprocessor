-- Memory stage.
--  - Written by z5488646 for the UNSW COMP3211 Design Project, 2026 T2.

-- For now, this is using wholly separate memory to instructions (noting this violates RISC-V's ISA) and does
-- so with combinational memory. For now, it also only has 64 slots (i.e., a single cache line). This also
-- makes several assumptions about data memory, namely that the address width matches the width of our registers,
-- that the data bus also matches the largest single transaction size (32 bits), and that memory is stored little-endian,
-- which is the default of RV32I assumed by C compilers.
-- TODO this needs to sign-extend if the variant is not LBU/LHU/LWU.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;

entity memory is
    port (
        clk : in std_logic;
        rst : in std_logic;
        valid_in : std_logic;
        register_write_value_in : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        register_write_src_in : in writeback_source_t;
        register_write_en_in : in std_logic;
        register_write_addr_in : in natural range 0 to X_REG_COUNT - 1;
        memory_addr : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        memory_write_data : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        memory_operation_width : in memory_op_width_t;
        memory_write_en : in std_logic;
        memory_read_result : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        -- Potentially meaningless value passed in from EX.
        register_write_value : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        register_write_src : out writeback_source_t;
        register_write_en : out std_logic;
        register_write_addr : out natural range 0 to X_REG_COUNT - 1;
        valid : out std_logic
    );
end memory;

architecture behavioural of memory is
    type data_mem_t is array (0 to MEMORY_SIZE - 1) of std_logic_vector(7 downto 0);
    signal data_memory : data_mem_t := (others => (others => '0'));
begin
    register_write_en <= register_write_en_in;
    register_write_src <= register_write_src_in;
    register_write_value <= register_write_value_in;
    register_write_addr <= register_write_addr_in;
    valid <= valid_in;

    process (clk, rst, valid_in, memory_addr, memory_write_en) begin
        if rst = '1' then
            data_memory <= (others => (others => '0'));
        elsif rising_edge(clk) then
            -- Since we're actually able to mutate things here, we must ensure that the data we're handling
            -- is actually valid. The easy way to do that is simply to assume that, if stalling, we'll be
            -- reading, but explicitly checking validity is better.
            if ?? valid_in then
                if ?? memory_write_en then
                    -- We'll assume that the decode stage already ensured that the address was aligned.
                    case memory_operation_width is
                        when BYTE =>
                            data_memory(to_integer(unsigned(memory_addr)))     <= memory_write_data(7  downto  0);
                        when HALFWORD =>
                            data_memory(to_integer(unsigned(memory_addr)))     <= memory_write_data(7  downto  0);
                            data_memory(to_integer(unsigned(memory_addr)) + 1) <= memory_write_data(15 downto  8);
                        when WORD =>
                            data_memory(to_integer(unsigned(memory_addr)))     <= memory_write_data(7  downto  0);
                            data_memory(to_integer(unsigned(memory_addr)) + 1) <= memory_write_data(15 downto  8);
                            data_memory(to_integer(unsigned(memory_addr)) + 2) <= memory_write_data(23 downto 16);
                            data_memory(to_integer(unsigned(memory_addr)) + 3) <= memory_write_data(31 downto 24);
                    end case;
                else
                    case memory_operation_width is
                        when BYTE =>
                            memory_read_result(7  downto  0) <= data_memory(to_integer(unsigned(memory_addr)));
                            memory_read_result(31 downto 8) <= (others => '0');
                        when HALFWORD =>
                            memory_read_result(7  downto  0) <= data_memory(to_integer(unsigned(memory_addr)));
                            memory_read_result(15 downto  8) <= data_memory(to_integer(unsigned(memory_addr)) + 1);
                            memory_read_result(31 downto 16) <= (others => '0');
                        when WORD =>
                            memory_read_result(7  downto  0) <= data_memory(to_integer(unsigned(memory_addr)));
                            memory_read_result(15 downto  8) <= data_memory(to_integer(unsigned(memory_addr)) + 1);
                            memory_read_result(23 downto 16) <= data_memory(to_integer(unsigned(memory_addr)) + 2);
                            memory_read_result(31 downto 24) <= data_memory(to_integer(unsigned(memory_addr)) + 3);
                    end case;
                end if;
            end if;
        end if;
    end process;
end architecture;