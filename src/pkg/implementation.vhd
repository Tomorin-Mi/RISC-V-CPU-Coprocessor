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
    type regfile_arr_t is array (0 to X_REG_COUNT) of std_logic_vector (REGISTER_WIDTH - 1 downto 0);

    -- Reset vector - this is what the PC is set to on reset.
    constant RESET_VECTOR : std_logic_vector (REGISTER_WIDTH - 1 downto 0) := X"80000000";

    -- Instruction array.
    type instructions_t is array (natural range <>) of std_logic_vector(31 downto 0);

    -- RAM size. We're using BRAMs for memory, and hence this is limited to the puny xc7a35t's ~219KiB of BRAM.
    constant MEMORY_SIZE : positive := 1024;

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

    -- Enum for the EX stage to communicate to the top level module how the PC should be handled.
    type pc_mut_type is (
        INCREMENT,  -- Normal behaviour: PC <- PC + 4
        SET,        -- Jumping
        ADD         -- ADDIU and branching
    );

    -- Pipeline registers.
    type if_id_reg_t is record
        valid : std_logic; -- For now this is not used - it will become relevant once the BRAMs are integrated.
        instruction : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0);
        instruction_pc : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0);
    end record;

    type id_ex_reg_t is record
        valid : std_logic;
        opcode_type : insfam_t;
        operand_1 : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        operand_2 : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        operand_1_addr : natural range 0 to X_REG_COUNT - 1;
        operand_2_addr : natural range 0 to X_REG_COUNT - 1;
        register_write_en : std_logic;
        alu_op : funct3_t;
        alu_sub_op : funct7_t;
        register_write_addr : natural range 0 to (X_REG_COUNT - 1);
        register_write_src : writeback_source_t;
    end record;

    type ex_mem_reg_t is record
        valid : std_logic;
        register_write_value : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        register_write_en : std_logic;
        register_write_src : writeback_source_t;
        register_write_addr : natural range 0 to X_REG_COUNT - 1;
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