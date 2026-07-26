-- RISC-V definitions package.
--  - Written by z5488646 for the UNSW COMP3211 Design Project, 2026 T2.

-- This package contains all definitions that come solely from the RISC-V base ISA.
-- Any implementation details or assignment details are elsewhere.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package riscv is
    constant REGISTER_WIDTH    : integer := 32;
    constant INSTRUCTION_WIDTH : integer := 32;
    constant X_REG_COUNT  : integer := 32;

    subtype opcode_t is std_logic_vector (6 downto 0);
    subtype funct3_t is std_logic_vector (2 downto 0);
    subtype funct7_t is std_logic_vector (6 downto 0);
    -- Only used here - it'll get turned into a natural in our actual code.
    subtype regidx_t is std_logic_vector (4 downto 0);

    -- The U-type instruction immediates need to be zero-padded. Since we do
    -- that in decode, we need to subtype them here.
    subtype immu_t is std_logic_vector(19 downto 0);

    -- Tell the execute step what to do.
    type insfam_t is (
        R,
        I,
        S,
        B,
        U,
        J        
    );

    -- Opcodes. Specifically, the family opcodes, followed by the operation encodings.
    constant OP_IMM    : opcode_t := "0010011";
    constant OP_REG    : opcode_t := "0110011";
    constant OP_LOAD   : opcode_t := "0000011";
    constant OP_STORE  : opcode_t := "0100011";
    constant OP_JAL    : opcode_t := "1101111";
    constant OP_JALR   : opcode_t := "1100111";
    constant OP_BRANCH : opcode_t := "1100011";
    constant OP_SYSTEM : opcode_t := "1110011";
    constant OP_LUI    : opcode_t := "0110111";
    constant OP_AUIPC  : opcode_t := "0010111";
    constant OP_FENCE  : opcode_t := "0001111";

    -- Values for the funct fields. There are two here, SUB and SRA, that
    -- are variants on the funct7 field, which aren't included here.
    constant OP_ADD    : funct3_t := "000";
    constant OP_SLL    : funct3_t := "001";
    constant OP_SLT    : funct3_t := "010";
    constant OP_SLTU   : funct3_t := "011";
    constant OP_XOR    : funct3_t := "100";
    constant OP_SRL    : funct3_t := "101";
    constant OP_OR     : funct3_t := "110";
    constant OP_AND    : funct3_t := "111";

    constant OP_SUB    : funct7_t := "0100000";
    constant OP_SRA    : funct7_t := "0100000";

    constant B_BEQ     : funct3_t := "000";
    constant B_BNE     : funct3_t := "001";
    constant B_BLT     : funct3_t := "010";
    constant B_BLTU    : funct3_t := "011";
    constant B_BGE     : funct3_t := "100";
    constant B_BGEU    : funct3_t := "101";

    -- These functions are all one-liners, placed here to keep any RISC-V specific encodings,
    -- including the positions of arguments within instructions, in one place.
    -- Immediate handling here is a bit messy, due to the number of instructions that have
    -- different schemes for the immediate. The constant INSTRUCTION_WIDTH is used for uniformity
    -- in signatures, but the function bodies themselves use fixed indices (specifically to allow
    -- the decoder to not do that).
    function get_opcode(instruction : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return opcode_t;
    function get_rs1(instruction    : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return regidx_t;
    function get_rs2(instruction    : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return regidx_t;
    function get_rd(instruction     : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return regidx_t;
    function get_funct3(instruction : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return funct3_t;
    function get_funct7(instruction : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return funct7_t;
    function get_imm12(instruction  : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return std_logic_vector;
    function get_immb(instruction   : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return std_logic_vector;
    function get_immj(instruction   : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return std_logic_vector;
    function get_imms(instruction   : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return std_logic_vector;
    function get_immu(instruction   : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return immu_t;
end package;

package body riscv is
    function get_opcode(instruction : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return opcode_t is begin
        return instruction(6 downto 0);
    end function;

    function get_rs1(instruction : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return regidx_t is begin
        return instruction(19 downto 15);
    end function;

    function get_rs2(instruction : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return regidx_t is begin
        return instruction(24 downto 20);
    end function;

    function get_rd(instruction : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return regidx_t is begin
        assert to_integer(unsigned(instruction(19 downto 15))) /= 10 report "Some instruction decoded rs1=10!" severity warning;
        return instruction(11 downto 7);
    end function;

    function get_funct3(instruction : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return funct3_t is begin
        return instruction(14 downto 12);
    end function;

    function get_funct7(instruction : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return funct7_t is begin
        return instruction(31 downto 25);
    end function;

    function get_imm12(instruction : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return std_logic_vector is begin
        return instruction(31 downto 20);
    end function;

    function get_immb(instruction : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return std_logic_vector is begin
        return instruction(31) & instruction(7) & instruction(30 downto 25) & instruction(11 downto 8) & "0";
    end function;

    function get_immj(instruction : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return std_logic_vector is begin
        return instruction(31) & instruction(19 downto 12) & instruction(20 downto 20) & instruction(30 downto 21) & "0";
    end function;

    function get_imms(instruction : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return std_logic_vector is begin
        return instruction(31 downto 25) & instruction(11 downto 7);
    end function;

    function get_immu(instruction : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0)) return immu_t is begin
        return instruction(31 downto 12);
    end function;
end package body;