-- Implementation details package.
--  - Written by z5488646 for the UNSW COMP3211 Design Project, 2026 T2.

library ieee;
use ieee.std_logic_1164.all;

use work.riscv.all;

-- This package contains any implementation details of the ISA, which includes
-- implementation-defined values like the reset vector, but also subtypes of
-- the RISC-V types (e.g., the register file array, which comes from the register
-- count and width).
-- It does not contain any parameters relating to the assignment.

package implementation is
    -- Register file type.
    type regfile_arr_t is array (0 to (X_REG_COUNT - 1)) of std_logic_vector (REGISTER_WIDTH - 1 downto 0);

    -- We split the 32-bit address space into four regions. Eventually the privileged
    -- architecture would supersede these hardcodings, but given this is targetting a
    -- puny xc7a35t with less then a quarter of a MiB of addressable memory at all,
    -- we're safe to hardcode.
    --
    -- The regions specifically are:
    --      - [0x00000000-0x00001000) - zero page, always invalid. Any loads/stores to here will trigger exceptions once Zicsr is implemented.
    --      - [0x00001000-0x80000000) - I/O.
    --      - [0x80000000-0xC0000000) - Program ROM. Stores to here cause exceptions.
    --      - [0xC0000000-0xFFFFFFFF] - Program RAM. Readable and writable.

    -- Reset vector - this is what the PC is set to on reset, and also defines the start of IMEM.
    constant RESET_VECTOR : std_logic_vector (REGISTER_WIDTH - 1 downto 0) := X"80000000";
    constant IMEM_START : std_logic_vector (REGISTER_WIDTH - 1 downto 0) := RESET_VECTOR;
    constant MEMORY_START : std_logic_vector (REGISTER_WIDTH - 1 downto 0) := X"F0000000";
    constant IO_BASE : std_logic_vector (REGISTER_WIDTH - 1 downto 0) := X"00004000";

    -- IO registers
    constant IO_SEGOUT_LO : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := X"00004001";
    constant IO_SEGOUT_HI : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := X"00004002";
    constant IO_SEGOUT_LED_LO : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := X"00004003";
    constant IO_SEGOUT_LED_HI : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := X"00004004";
    constant IO_SEGOUT_SW_LO : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := X"00004005";
    constant IO_SEGOUT_SW_HI : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := X"00004006";
    constant IO_UART_TX : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := X"00004007";
    constant IO_UART_RX : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := X"00004008";
    constant IO_UART_CTRL : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := X"00004009";

    -- Instruction array.
    type instructions_t is array (natural range <>) of std_logic_vector(31 downto 0);

    -- RAM size. We're using BRAMs for memory, and hence this is limited to the puny xc7a35t's ~219KiB of BRAM. Since
    -- the one we actually synthesize interleaves four segments, and since we synthesize it using 8-bit blocks, it will
    -- round up to the x9 configuration, pushing the closest 'round' number to that of 192KiB up to 216KiB, with our
    -- address range totalling with this to cause overutilization of the BRAMs. Hence when synthesizing, we drop this
    -- to 128KiB, and all of the synth C programs link against that as the ceiling of memory.
    constant MEMORY_SIZE : positive := 196608;

    -- Not even enough to run MS-DOS (>=5.0).
    constant SYNTH_MEMORY_SIZE : positive := 131072;

    type memory_op_width_t is (
        BYTE,
        HALFWORD,
        WORD
    );

    -- Readability assistant two-value enums.
    type writeback_source_t is (
        ALU,
        MEM
    );

    type branch_vector_t is (
        ABSOLUTE,
        RELATIVE
    );


    -- Pipeline registers.
    type if_id_reg_t is record
        valid : std_logic; -- For now this is not used - it will become relevant once the BRAMs are integrated.
        instruction : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0);
        instruction_pc : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    end record;

    type id_ex_reg_t is record
        valid : std_logic;
        opcode_type : insfam_t;
        operand_1 : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        operand_2 : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        operand_1_addr : natural range 0 to (X_REG_COUNT - 1);
        operand_2_addr : natural range 0 to (X_REG_COUNT - 1);
        mem_write_addr : natural range 0 to (X_REG_COUNT - 1);
        register_write_en : std_logic;
        alu_op : funct3_t;
        alu_sub_op : funct7_t;
        register_write_addr : natural range 0 to (X_REG_COUNT - 1);
        register_write_src : writeback_source_t;
        instr_pc : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        memory_write_en : std_logic;
        memory_op_width : memory_op_width_t;
        memory_read_unsigned : std_logic;
        memory_write_data : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        is_lui : std_logic;

        --COPROCESSOR CONTROL SIGNAL / OP CODE
        coproc_en : std_logic;
        coproc_op : funct3_t;
    end record;

    type ex_mem_reg_t is record
        valid : std_logic;
        register_write_value : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        register_write_en : std_logic;
        register_write_src : writeback_source_t;
        register_write_addr : natural range 0 to X_REG_COUNT - 1;
        memory_write_en : std_logic;
        memory_op_width : memory_op_width_t;
        memory_read_unsigned : std_logic;
        memory_write_data : std_logic_vector (REGISTER_WIDTH - 1 downto 0);

        --COPROCESSOR CONTROL SIGNAL / OP CODE / rs1 address
        coproc_en : std_logic;
        coproc_op : funct3_t;
        coproc_src_a : std_logic_vector (REGISTER_WIDTH - 1 downto 0); 
    end record;

    type mem_wb_reg_t is record
        valid : std_logic;
        register_write_value : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        register_write_src : writeback_source_t;
        register_write_en : std_logic;
        memory_write_value : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        register_write_addr : natural range 0 to X_REG_COUNT - 1;
    end record;
end package;
