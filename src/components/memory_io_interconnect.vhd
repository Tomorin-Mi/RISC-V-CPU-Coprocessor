-- Routes processor data-memory accesses to either data memory or board I/O.
-- Written by z5535409 for the UNSW COMP3211 Design Project, 2026 T2. Extended by z5488646.

-- This acts as the 'router' for memory reads/writes from the memory stage. Specifically,
-- it controls whether they go to IMEM (and bubble fetch), DMEM (and stall for a cycle),
-- or an IO register (and maybe stall).

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;

entity memory_io_interconnect is
    port (
        -- Processor-side interface.
        core_addr : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        core_write_data : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        core_write_en : in std_logic;
        core_write_width : in natural range 1 to 4;
        core_read_data : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        core_valid : out std_logic;

        -- External data-memory interface.
        dmem_addr : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        dmem_read_data : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        dmem_valid : in std_logic;
        dmem_write_data : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        dmem_write_en : out std_logic;
        dmem_write_width : out natural range 1 to 4;

        imem_addr : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        imem_data : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        imem_valid : in std_logic;
        imem_active : out std_logic;

        -- I/O subsystem interface.
        io_addr : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        io_write_data : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        io_write_en : out std_logic;
        io_read_data : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        io_hit : in std_logic
    );
end entity;

architecture rtl of memory_io_interconnect is
    type addr_range_t is (
        IO,
        IMEM,
        DMEM,
        INVALID
    );

    signal addr_range : addr_range_t;
begin
    -- The address signals get driven regardless of which one is actually
    -- active. We assume that for the components accessed simultaneously
    -- by two different components (fetch and memory for IMEM, memory and
    -- the co-processor for DMEM), a bus arbiter will handle this and stall
    -- one of them.
    dmem_addr <= core_addr;
    io_addr <= core_addr;
    imem_addr <= core_addr;

    dmem_write_data <= core_write_data;
    dmem_write_width <= core_write_width;
    io_write_data <= core_write_data;

    -- Used to signal the bus arbiter, and that fetch needs stalling.
    imem_active <= '1' when addr_range = IMEM else '0';

    -- Write enable signals are conditional on that region actually being
    -- targetted. Reads from random addresses above are mostly inconsequential.
    dmem_write_en <= '1' when (core_write_en = '1') and addr_range = DMEM else '0';
    io_write_en <= '1' when (core_write_en = '1') and addr_range = IO else '0';

    process (all) begin
        if unsigned(core_addr) < unsigned(IO_BASE) then
            -- Zero page - always invalid.
            addr_range <= INVALID;
            core_valid <= '0';
            core_read_data <= (others => '0');
        elsif unsigned(core_addr) < unsigned(IMEM_START) then
            addr_range <= IO;
            core_valid <= io_hit;
            core_read_data <= io_read_data;
        elsif unsigned(core_addr) < unsigned(MEMORY_START) then
            addr_range <= IMEM;
            core_valid <= imem_valid;
            core_read_data <= imem_data;
        elsif unsigned(core_addr) < (unsigned(MEMORY_START) + MEMORY_SIZE) then 
            addr_range <= DMEM;
            core_valid <= dmem_valid;
            core_read_data <= dmem_read_data;
        else
            -- Too high.
            addr_range <= INVALID;
            core_valid <= '0';
            core_read_data <= (others => '0');
        end if;   
    end process;
end architecture;