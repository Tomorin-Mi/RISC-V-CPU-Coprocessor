-- Forwarding unit.
--  - Written by z5488646 for the UNSW COMP3211 Design Project, 2026 T2.

-- This is the forwarding unit for the EX stage. The ID stage has a separate one
-- for branch comparisons.

library ieee;
use ieee.std_logic_1164.all;

use work.riscv.all;
use work.implementation.all;

entity forwarding_unit is
    port (
        mem_register_write_addr : in natural range 0 to X_REG_COUNT - 1;
        mem_register_alu_write_val : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        -- This one is the odd one out - it comes from the combinational output of memory,
        -- not the ex/mem interstage register, which fixes hazards caused by loads
        -- immediately followed by ALU operations.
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
        ex_operand_1_addr : in natural range 0 to X_REG_COUNT - 1;
        ex_operand_2_addr : in natural range 0 to X_REG_COUNT - 1;
        mem_write_addr : in natural range 0 to X_REG_COUNT - 1;
        ex_insn_type : in insfam_t;
        operand_1_hazard : out std_logic;
        operand_2_hazard : out std_logic;
        mem_write_hazard : out std_logic;
        operand_1_override_val : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        operand_2_override_val : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        mem_write_hazard_override_val : out std_logic_vector (REGISTER_WIDTH - 1 downto 0)
    );
end forwarding_unit;

architecture rtl of forwarding_unit is
    -- Here 'relevant' means 'read from the register file', not 'completely unused', since
    -- we reuse the operand slots for immediates for some instructions.
    signal operand_1_relevant : std_logic;
    signal operand_2_relevant : std_logic;
    signal mem_write_val_relevant : std_logic;
begin
    -- For each operand, if it is present in the EX/MEM register, then override its value, else if
    -- it is present in the MEM/WB register, override its value, else ignore it.

    -- Operand 1 has some extra details - it needs to know where the read source is coming from.
    -- TODO once data memory is non-combinational, this must also stall IF/ID/EX until MEM clears.
    operand_1_relevant <= '1' when ex_insn_type /= J and ex_insn_type /= U else '0';
    process (
        mem_valid,
        operand_1_relevant,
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
        wb_register_mem_write_val,
        ex_operand_1_addr
    ) begin
        if (?? mem_valid) and (?? operand_1_relevant) and (?? mem_register_write_en) and mem_register_write_addr = ex_operand_1_addr and mem_register_write_addr /= 0 then
            operand_1_hazard <= '1';
            if mem_register_write_src = ALU then
                operand_1_override_val <= mem_register_alu_write_val;
            else
                operand_1_override_val <= mem_register_mem_write_val;
            end if;
        elsif (?? wb_valid) and (?? operand_1_relevant) and (?? wb_register_write_en) and wb_register_write_addr = ex_operand_1_addr and wb_register_write_addr /= 0 then
            operand_1_hazard <= '1';
            if wb_register_write_src = ALU then
                operand_1_override_val <= wb_register_alu_write_val;
            else
                operand_1_override_val <= wb_register_mem_write_val;
            end if;
        else
            operand_1_hazard <= '0';
            operand_1_override_val <= (others => '0');
        end if;
    end process;
    
    -- Operand 2 is meaningless or not a register for I, J, and U instructions. It is relevant for stores,
    -- but in that instance it is as the write value and forwarded separately below.
    operand_2_relevant <= '1' when ex_insn_type /= J and ex_insn_type /= U and ex_insn_type /= I and ex_insn_type /= S else '0';
    process (
        mem_valid,
        operand_2_relevant,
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
        wb_register_mem_write_val,
        ex_operand_2_addr
    ) begin
        if (?? mem_valid) and (?? operand_2_relevant) and (?? mem_register_write_en) and mem_register_write_addr = ex_operand_2_addr and mem_register_write_addr /= 0 then
            operand_2_hazard <= '1';
            if mem_register_write_src = ALU then
                operand_2_override_val <= mem_register_alu_write_val;
            else
                operand_2_override_val <= mem_register_mem_write_val;
            end if;
        elsif (?? wb_valid) and (?? operand_2_relevant) and (?? wb_register_write_en) and wb_register_write_addr = ex_operand_2_addr and wb_register_write_addr /= 0 then
            operand_2_hazard <= '1';
            if wb_register_write_src = ALU then
                operand_2_override_val <= wb_register_alu_write_val;
            else
                operand_2_override_val <= wb_register_mem_write_val;
            end if;
        else
            operand_2_hazard <= '0';
            operand_2_override_val <= (others => '0');
        end if;
    end process;

    mem_write_val_relevant <= '1' when ex_insn_type = S else '0';
    process (
        mem_valid,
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
        wb_register_mem_write_val,
        mem_write_val_relevant,
        mem_write_addr
    ) begin
        if (?? mem_valid) and (?? mem_write_val_relevant) and (?? mem_register_write_en) and mem_register_write_addr = mem_write_addr and mem_register_write_addr /= 0 then
            mem_write_hazard <= '1';
            if mem_register_write_src = ALU then
                mem_write_hazard_override_val <= mem_register_alu_write_val;
            else
                mem_write_hazard_override_val <= mem_register_mem_write_val;
            end if;
        elsif (?? wb_valid) and (?? mem_write_val_relevant) and (?? wb_register_write_en) and wb_register_write_addr = mem_write_addr and wb_register_write_addr /= 0 then
            mem_write_hazard <= '1';
            if wb_register_write_src = ALU then
                mem_write_hazard_override_val <= wb_register_alu_write_val;
            else
                mem_write_hazard_override_val <= wb_register_mem_write_val;
            end if;
        else
            mem_write_hazard <= '0';
            mem_write_hazard_override_val <= (others => '0');
        end if;
    end process;
end architecture;