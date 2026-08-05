-- Forwarding unit.
--  - Written by z5488646 for the UNSW COMP3211 Design Project, 2026 T2.

-- This is the forwarding unit for the ID stage. Unlike EX, we have to worry
-- also about stalling under certain circumstances.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;

entity branch_forwarding_unit is
    port (
        instr : in std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0);
        ex_register_write_addr : in natural range 0 to X_REG_COUNT - 1;
        ex_register_alu_write_val : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        ex_register_write_en : in std_logic;
        ex_register_write_src : in writeback_source_t;
        ex_valid : in std_logic;
        mem_register_write_addr : in natural range 0 to X_REG_COUNT - 1;
        mem_register_alu_write_val : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        mem_register_mem_write_val : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        mem_register_write_en : in std_logic;
        mem_register_write_src : in writeback_source_t;
        mem_valid : in std_logic;
        wb_register_write_addr : in natural range 0 to X_REG_COUNT - 1;
        wb_register_alu_write_val : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        wb_register_mem_write_val : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        wb_register_write_en : in std_logic;
        wb_register_write_src : in writeback_source_t;
        wb_valid : in std_logic;
        operand_1_hazard : out std_logic;
        operand_2_hazard : out std_logic;
        operand_1_override_val : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        operand_2_override_val : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        branch_stall : out std_logic
    );
end branch_forwarding_unit;

architecture rtl of branch_forwarding_unit is
    -- The relevance of these is helpfully simply whether a branch instruction is
    -- being decoded or not.
    signal operand_1_relevant : std_logic;
    signal operand_2_relevant : std_logic;
    signal operand_1_addr : natural range X_REG_COUNT - 1 downto 0;
    signal operand_2_addr : natural range X_REG_COUNT - 1 downto 0;
    signal operand_1_branch_stall : std_logic;
    signal operand_2_branch_stall : std_logic;
begin
    -- TODO once data memory is non-combinational, this must also stall until MEM clears.

    -- This has a number of complications, namely that we need the addresses of the two
    -- operands before they are decoded, and whether we're dealing with a branch instruction.
    operand_1_relevant <= '1' when get_opcode(instr) = OP_BRANCH or get_opcode(instr) = OP_JALR else '0';
    operand_1_addr <= to_integer(unsigned(get_rs1(instr)));
    process (
        ex_valid,
        ex_register_write_en,
        ex_register_write_addr,
        ex_register_write_src,
        ex_register_alu_write_val,
        mem_valid,
        operand_1_relevant,
        operand_1_addr,
        mem_register_write_en,
        mem_register_write_addr,
        mem_register_write_src,
        mem_register_alu_write_val,
        mem_register_mem_write_val,
        wb_valid,
        wb_register_write_en,
        wb_register_write_addr,
        wb_register_write_src,
        wb_register_alu_write_val,
        wb_register_mem_write_val
    ) begin
        if (ex_valid = '1') and (operand_1_relevant = '1') and (ex_register_write_en = '1') and ex_register_write_addr = operand_1_addr and ex_register_write_addr /= 0 then
            operand_1_hazard <= '1';
            if ex_register_write_src = ALU then
                operand_1_override_val <= ex_register_alu_write_val;
                operand_1_branch_stall <= '0';
            else
                -- Stall. This prohibits fetch and decode's registers, or the PC, from changing.
                operand_1_override_val <= (others => '0');
                operand_1_branch_stall <= '1';
            end if;
        elsif (mem_valid = '1') and (operand_1_relevant = '1') and (mem_register_write_en = '1') and mem_register_write_addr = operand_1_addr and mem_register_write_addr /= 0 then
            operand_1_hazard <= '1';
            operand_1_branch_stall <= '0';
            if mem_register_write_src = ALU then
                operand_1_override_val <= mem_register_alu_write_val;
            else
                operand_1_override_val <= mem_register_mem_write_val;
            end if;
        elsif (wb_valid = '1') and (operand_1_relevant = '1') and (wb_register_write_en = '1') and wb_register_write_addr = operand_1_addr and wb_register_write_addr /= 0 then
            operand_1_hazard <= '1';
            operand_1_branch_stall <= '0';
            if wb_register_write_src = ALU then
                operand_1_override_val <= wb_register_alu_write_val;
            else
                operand_1_override_val <= wb_register_mem_write_val;
            end if;
        else
            operand_1_hazard <= '0';
            operand_1_branch_stall <= '0';
            operand_1_override_val <= (others => '0');
        end if;
    end process;
    
    -- This needs the full logic of the above, since a branch instruction is similar to an R-type
    -- instruction where both operands are relevant.
    operand_2_relevant <= '1' when get_opcode(instr) = OP_BRANCH else '0';
    operand_2_addr <= to_integer(unsigned(get_rs2(instr)));
    process (
        ex_valid,
        ex_register_write_en,
        ex_register_write_addr,
        ex_register_write_src,
        ex_register_alu_write_val,
        mem_valid,
        operand_2_relevant,
        operand_2_addr,
        mem_register_write_en,
        mem_register_write_addr,
        mem_register_write_src,
        mem_register_alu_write_val,
        mem_register_mem_write_val,
        wb_valid,
        wb_register_write_en,
        wb_register_write_addr,
        wb_register_write_src,
        wb_register_alu_write_val,
        wb_register_mem_write_val
    ) begin
        if (ex_valid = '1') and (operand_2_relevant = '1') and (ex_register_write_en = '1') and ex_register_write_addr = operand_2_addr and ex_register_write_addr /= 0 then
            operand_2_hazard <= '1';
            if ex_register_write_src = ALU then
                operand_2_override_val <= ex_register_alu_write_val;
                operand_2_branch_stall <= '0';
            else
                -- Stall. This prohibits fetch and decode's registers, or the PC, from changing.
                operand_2_override_val <= (others => '0');
                operand_2_branch_stall <= '1';
            end if;
        elsif (mem_valid = '1') and (operand_2_relevant = '1') and (mem_register_write_en = '1') and mem_register_write_addr = operand_2_addr and mem_register_write_addr /= 0 then
            operand_2_hazard <= '1';
            operand_2_branch_stall <= '0';
            if mem_register_write_src = ALU then
                operand_2_override_val <= mem_register_alu_write_val;
            else
                operand_2_override_val <= mem_register_mem_write_val;
            end if;
        elsif (wb_valid = '1') and (operand_2_relevant = '1') and (wb_register_write_en = '1') and wb_register_write_addr = operand_2_addr and wb_register_write_addr /= 0 then
            operand_2_hazard <= '1';
            operand_2_branch_stall <= '0';
            if wb_register_write_src = ALU then
                operand_2_override_val <= wb_register_alu_write_val;
            else
                operand_2_override_val <= wb_register_mem_write_val;
            end if;
        else
            operand_2_hazard <= '0';
            operand_2_branch_stall <= '0';
            operand_2_override_val <= (others => '0');
        end if;
    end process;

    branch_stall <= operand_1_branch_stall or operand_2_branch_stall;
end architecture;