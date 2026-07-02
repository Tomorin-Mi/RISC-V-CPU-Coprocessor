-- Decoder unit.
--  - Written by z5488646 for the UNSW COMP3211 Design Project, 2026 T2.

-- This decodes the instruction, asserting any necessary
-- control signals, as well as providing register operands.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;

entity decode is
    port (
        -- Values that come from the fetch interstage.
        -- This is not actually used for any data, as this entity is combinational.
        -- It just disarms the debug assertions while high.
        rst : in std_logic;
        instr : in std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0);
        valid_in : in std_logic;
        -- Values that come from the register file. These map directly to the register
        -- file, and reads are assumed combinational.
        register_file_reg_a_idx : out natural range 0 to (X_REG_COUNT - 1);
        register_file_reg_b_idx : out natural range 0 to (X_REG_COUNT - 1);
        register_file_reg_a_data : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        register_file_reg_b_data : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        -- Actual outputs, including decoder signals and signals relevant for later stages.
        valid : out std_logic;
        opcode_type : out insfam_t;
        operand_1 : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        operand_2 : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        operand_1_addr : out natural range 0 to X_REG_COUNT - 1;
        operand_2_addr : out natural range 0 to X_REG_COUNT - 1;
        register_write_en : out std_logic;
        alu_op : out funct3_t;
        alu_sub_op : out funct7_t;
        register_write_addr : out natural range 0 to (X_REG_COUNT - 1);
        register_write_src : out writeback_source_t
    );
end decode;

architecture behavioural of decode is
    -- Sign extension.
    -- TODO put this in a package so it can be unit tested and re-used in MEM for loads.
    function sign_extend(
            src : std_logic_vector;
            dst_width : integer
            ) return std_logic_vector is
            variable extended : std_logic_vector (dst_width - 1 downto 0) := (others => '0');
        begin
            -- Helpfully this will also fail any VUnit tests that run this.
            assert (src'length < dst_width)
                report "sign_extend called with source less than destination"
                severity error;

            if src'length = 1 then
                extended := (others => src(0));
            else
                extended(src'length - 2 downto 0) := src(src'high - 1 downto src'low);

                for i in 0 to extended'length - src'length loop
                    extended(extended'length - 1 - i) := src(src'high);
                end loop;
            end if;

            return extended;
        end function;
begin
    -- Most of these are combinational. We always drive the outputs, since an invalid input
    -- will drive the valid signal low, which will also cause later stages to NOP/not be
    -- considered in hazard stalls.
    valid <= valid_in;
    alu_op <= get_funct3(instr);
    alu_sub_op <= get_funct7(instr);
    register_file_reg_a_idx <= to_integer(unsigned(get_rs1(instr)));
    register_file_reg_b_idx <= to_integer(unsigned(get_rs2(instr)));
    operand_1 <= register_file_reg_a_data;
    operand_1_addr <= to_integer(unsigned(get_rs1(instr)));
    operand_2_addr <= to_integer(unsigned(get_rs2(instr)));
    register_write_addr <= to_integer(unsigned(get_rd(instr)));
    
    -- Now the big Opcode switch that determines operations.
    process (rst, instr, register_file_reg_b_data, valid_in) begin
        register_write_en <= '0';

        case get_opcode(instr) is
            when OP_REG =>
                -- Register to register operation.
                register_write_en <= '1';
                operand_2 <= register_file_reg_b_data;
                opcode_type <= R;
                register_write_src <= ALU;
            when OP_IMM =>
                register_write_en <= '1';
                operand_2 <= sign_extend(get_imm12(instr), REGISTER_WIDTH);
                opcode_type <= I;
                register_write_src <= ALU;
            when OP_BRANCH =>
                -- TODO
                assert false
                    report "Encountered unimplemented opcode " & to_string(get_opcode(instr))
                    severity failure;

                opcode_type <= B;
                register_write_en <= '0';
                -- Nothing actually gets written here.
                register_write_src <= ALU;
            when OP_LOAD =>
                -- TODO
                assert false
                    report "Encountered unimplemented opcode " & to_string(get_opcode(instr))
                    severity failure;
                opcode_type <= I;
                register_write_src <= MEM;
                register_write_en <= '1';
            when OP_JUMP =>
                -- TODO
                assert false
                    report "Encountered unimplemented opcode " & to_string(get_opcode(instr))
                    severity failure;
                null;
                opcode_type <= J;
            when others =>
                -- TODO
                assert rst = '1' or valid_in = '0'
                    report "Encountered unimplemented opcode " & to_string(get_opcode(instr))
                    severity failure;
                null;
        end case;
    end process;

end architecture;