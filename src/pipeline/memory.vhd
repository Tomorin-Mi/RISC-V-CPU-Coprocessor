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
    function sign_extend(
        src : std_logic_vector;
        dst_width : integer
    ) return std_logic_vector is
        variable extended : std_logic_vector (dst_width - 1 downto 0) := (others => '0');
        -- Avoids an annoying GHDL error regarding the ambiguous direction of src.
        variable source : std_logic_vector (src'length - 1 downto 0) := src;
    begin
        -- Helpfully this will also fail any VUnit tests that run this.
        assert (source'length < dst_width)
            report "sign_extend called with source less than destination"
            severity error;

        if source'length = 1 then
            extended := (others => source(0));
        else
            extended(source'length - 2 downto 0) := source(source'high - 1 downto source'low);

            for i in 0 to extended'length - source'length loop
                extended(extended'length - 1 - i) := source(source'high);
            end loop;
        end if;

        return extended;
    end function;

    function swap_endianess(
        val : std_logic_vector
    ) return std_logic_vector is
        variable val_norm : std_logic_vector (val'length - 1 downto 0) := val;
        variable ret : std_logic_vector(val'length - 1 downto 0);
        constant num_bytes : integer := val'length / 8;
    begin
        assert val'length mod 8 = 0
            report "Endianess swap function recieved an input with a length not a multiple of 8."
            severity error;

        for i in 0 to num_bytes - 1 loop
            ret((num_bytes - i) * 8 - 1 downto (num_bytes - i - 1) * 8) := val_norm(i * 8 + 7 downto i * 8);
        end loop;

        return ret;
    end function;
begin
    register_write_en <= register_write_en_in;
    register_write_src <= register_write_src_in;
    register_write_value <= register_write_value_in;
    register_write_addr <= register_write_addr_in;
    valid <= valid_in;

    -- For now, this is combinational to data memory. Eventually though,
    -- this will get complicated once we can no longer assume each of these
    -- operations is combinational.
    data_mem_addr <= memory_addr;
    data_mem_write_en <= memory_write_en and valid_in;

    process (memory_write_data, memory_operation_width) is
    begin
        case memory_operation_width is
            when WORD =>
                data_mem_write_data <= swap_endianess(memory_write_data);
            when HALFWORD =>
                data_mem_write_data(15 downto 0) <= swap_endianess(memory_write_data(15 downto 0));
            when BYTE =>
                data_mem_write_data(7 downto 0) <= memory_write_data(7 downto 0);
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
                report "Memory operation width translator encountered illegal width value" severity error;
        end case;
    end process;
    
    process (memory_read_unsigned, data_mem_data, memory_operation_width) begin
        if not (?? memory_read_unsigned) then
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