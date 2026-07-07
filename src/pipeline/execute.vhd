-- Execute stage.
--  - Written by z5488646 for the UNSW COMP3211 Design Project, 2026 T2.

-- This conducts computation of the PC set logic for branches,
-- the actual ALU result determination for R-type and I-type instructions,
-- and a few other tasks.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;

entity execute is
    port (
        rst : in std_logic;
        valid_in : in std_logic;
        instr_type : in insfam_t;
        operand_1 : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        operand_2 : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        -- Needed for AUIPC.
        pc : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        alu_op : in funct3_t;
        alu_sub_op : in funct7_t;
        register_write_en_in : in std_logic;
        register_write_addr_in : in natural range 0 to (X_REG_COUNT - 1);
        register_write_src_in : in writeback_source_t;
        -- Outputs, including propagated control signals from decode.
        valid : out std_logic;
        register_write_value : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
        pc_mutation_action : out pc_mut_type;
        register_write_en : out std_logic;
        register_write_addr : out natural range 0 to (X_REG_COUNT - 1);
        register_write_src : out writeback_source_t
    );
end execute;

architecture behavioural of execute is
    signal alu_result : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
begin
    valid <= valid_in;
    register_write_en <= register_write_en_in;
    register_write_addr <= register_write_addr_in;
    register_write_src <= register_write_src_in;

    -- We drive the ALU irrespective of what the instruction is. System instructions
    -- or instructions that write special values, e.g., branch and jump instructions,
    -- override the value passed to writeback.
    process (rst, valid_in, alu_op, alu_sub_op, instr_type, operand_1, operand_2) begin
        pc_mutation_action <= INCREMENT;

        case alu_op is
            when OP_ADD =>
                -- Glorious RISC-V allows ignoring integer overflow, so no exception
                -- needed here.
                if alu_sub_op = OP_SUB and instr_type = R then
                    alu_result <= std_logic_vector(unsigned(operand_1) - unsigned(operand_2));
                else
                    alu_result <= std_logic_vector(unsigned(operand_1) + unsigned(operand_2));
                end if;
            when OP_SLL =>
                    alu_result <= std_logic_vector(shift_left(unsigned(operand_1), to_integer(unsigned(operand_2(4 downto 0)))));
            when OP_SLT =>
                if signed(operand_1) < signed(operand_2) then
                    alu_result <= std_logic_vector(to_unsigned(1, REGISTER_WIDTH));
                else
                    alu_result <= std_logic_vector(to_unsigned(0, REGISTER_WIDTH));
                end if;
            when OP_SLTU =>
                if unsigned(operand_1) < unsigned(operand_2) then
                    alu_result <= std_logic_vector(to_unsigned(1, REGISTER_WIDTH));
                else
                    alu_result <= std_logic_vector(to_unsigned(0, REGISTER_WIDTH));
                end if;
            when OP_XOR =>
                alu_result <= operand_1 xor operand_2;
            when OP_SRL =>
                if alu_sub_op = OP_SRA then
                    -- Also-glorious VHDL-2008 added a shift right arithmetic operator.
                    alu_result <= std_logic_vector(signed(operand_1) sra to_integer(unsigned(operand_2(4 downto 0))));
                else
                    alu_result <= std_logic_vector(shift_right(unsigned(operand_1), to_integer(unsigned(operand_2(4 downto 0)))));
                end if;
            when OP_OR =>
                alu_result <= operand_1 or operand_2;
            when OP_AND =>
                alu_result <= operand_1 and operand_2;
            when others =>
                -- Shouldn't be possible unless we just powered on or there's an issue
                -- with the decoder.
                assert rst = '1' or valid_in = '0'
                    report "Unknown value of funct3_t provided: " & to_string(alu_op)
                    severity error;
        end case;
    end process;

    -- Register write mux. This is driven irrespective of the to-be-forwarded register
    -- write signal passed through to writeback.
    process (instr_type, alu_result, pc) begin
        case instr_type is
            when R =>
                register_write_value <= alu_result;
            when I =>
                register_write_value <= alu_result;
            when S =>
                -- Store instruction, no write value. We'll drive it
                -- to zero anyway to avoid synthesizers inferring this
                -- as a latch.
                register_write_value <= (others => '0');
            when B =>
                -- Branch instruction, also no write value.
                register_write_value <= (others => '0');
            when U =>
                -- This is LUI and AUIPC.
                -- TODO implement these!
                register_write_value <= (others => '0');
            when J =>
                -- Jumps. This stores the address of the instruction
                -- after the jump.
                register_write_value <= std_logic_vector(unsigned(pc) + (INSTRUCTION_WIDTH / 8));
        end case;
    end process;
end architecture;