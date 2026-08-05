-- Memory stage.
--  - Written by z5488646 for the UNSW COMP3211 Design Project, 2026 T2.

-- For now, this is using wholly separate memory to instructions (noting this violates RISC-V's ISA) and does
-- so with combinational memory. This also makes several assumptions about data memory, namely that the
-- address width matches the width of our registers, that the data bus also matches the largest single
-- transaction size (32 bits), and that memory is stored little-endian, which is the default of RV32I assumed
-- by C compilers.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;
use work.functions.all;

entity memory is
    port (
        valid_in : std_logic;
        register_write_value_in : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        register_write_src_in : in writeback_source_t;
        register_write_en_in : in std_logic;
        register_write_addr_in : in natural range 0 to X_REG_COUNT - 1;

        -- Mappings to external data memory pins. This makes several assumptions:
        --   - Writes always succeed on a rising edge if the en pin is high,
        --   - Reads are combinational,
        --   - One transfer is the same width as a register, being 32 bits,
        --   - Memory supports variable width.
        -- These will be invalidated once we transition to combinational memory,
        -- and the last one will be removed if we were to implement a cache here.
        data_mem_addr : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        data_mem_data : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        -- Unused for now, but here to match that from the fetch step.
        data_mem_valid : in std_logic;
        data_mem_write_en : out std_logic;
        data_mem_write_data : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        data_mem_write_width : out natural range 1 to 4;
        
        -- This serves as an explicit notification that we're performing a read.
        read_operation_active : out std_logic;

        memory_addr : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        memory_write_data : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        memory_operation_width : in memory_op_width_t;
        memory_write_en : in std_logic;
        memory_read_result : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        memory_read_unsigned : in std_logic;

        register_write_value : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        register_write_src : out writeback_source_t;
        register_write_en : out std_logic;
        register_write_addr : out natural range 0 to X_REG_COUNT - 1;
        valid : out std_logic
    );
end memory;

architecture behavioural of memory is
begin
    register_write_en <= register_write_en_in;
    register_write_src <= register_write_src_in;
    register_write_value <= register_write_value_in;
    register_write_addr <= register_write_addr_in;
    valid <= '1' when (valid_in = '1') and (register_write_src /= MEM or (data_mem_valid = '1')) else '0';

    -- For now, this is combinational to data memory. Eventually though,
    -- this will get complicated once we can no longer assume each of these
    -- operations is combinational.
    data_mem_addr <= memory_addr;
    data_mem_write_en <= memory_write_en and valid_in;

    -- It's valid, and coming from memory, hence the read actually matters.
    read_operation_active <= '1' when (valid_in = '1') and register_write_src = MEM and (register_write_en = '1') else '0';

    process (memory_write_data, memory_operation_width) is
    begin
        case memory_operation_width is
            when WORD =>
                data_mem_write_data <= swap_endianess(memory_write_data);
            when HALFWORD =>
                data_mem_write_data(31 downto 16) <= (others => '0');
                data_mem_write_data(15 downto 0) <= swap_endianess(memory_write_data(15 downto 0));
            when BYTE =>
                data_mem_write_data(31 downto 8) <= (others => '0');
                data_mem_write_data(7 downto 0) <= memory_write_data(7 downto 0);
            when others =>
                -- Not possible - here to placate Vivado.
                data_mem_write_data <= (others => '0');
        end case;
    end process;

    process (memory_operation_width) begin
        case memory_operation_width is
            when WORD =>
                data_mem_write_width <= 4;
            when HALFWORD =>
                data_mem_write_width <= 2;
            when BYTE =>
                data_mem_write_width <= 1;
            when others =>
                data_mem_write_width <= 1;
                report "Memory operation width translator encountered illegal width value" severity error;
        end case;
    end process;
    
    process (memory_read_unsigned, data_mem_data, memory_operation_width) begin
        if not (memory_read_unsigned = '1') then
            case memory_operation_width is
                when WORD =>
                    -- No sign extension required.
                    memory_read_result <= swap_endianess(data_mem_data);
                when HALFWORD =>
                    memory_read_result <= sign_extend(swap_endianess(data_mem_data(31 downto 16)), 32);
                when BYTE =>
                    memory_read_result <= sign_extend(data_mem_data(31 downto 24), 32);
                when others =>
                    memory_read_result <= (others => '0');
                    report "Memory operation width translator encountered illegal width value" severity error;
            end case;
        else
            case memory_operation_width is
                when WORD =>
                    memory_read_result <= swap_endianess(data_mem_data);
                when HALFWORD =>
                    memory_read_result(31 downto 16) <= (others => '0');
                    memory_read_result(15 downto 0) <= swap_endianess(data_mem_data(31 downto 16));
                when BYTE =>
                    memory_read_result(31 downto 8) <= (others => '0');
                    memory_read_result(7 downto 0) <= data_mem_data(31 downto 24);
                when others =>
                    memory_read_result <= (others => '0');
                    report "Memory operation width translator encountered illegal width value" severity error;
            end case;
        end if;
    end process;

end architecture;