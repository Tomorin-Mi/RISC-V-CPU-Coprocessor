-- Decoder unit.
--  - Written by z5488646 for the UNSW COMP3211 Design Project, 2026 T2.

-- This decodes the instruction, asserting any necessary
-- control signals, as well as providing register operands.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;
use work.functions.all;
use work.assignment.all;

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
        register_write_src : out writeback_source_t;
        memory_write_en : out std_logic;
        memory_op_width : out memory_op_width_t;
        memory_read_unsigned : out std_logic;
        memory_write_data : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        memory_write_data_addr : out natural range 0 to X_REG_COUNT - 1;

        -- Branch/jump specific stuff. This needs to route back to the fetch unit, invalidating
        -- valid_in on the next cycle and causing it to re-fetch whatever it will retrieve this
        -- cycle.
        branch_comparator_operand_1_override : in std_logic;
        branch_comparator_operand_1_override_val : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        branch_comparator_operand_2_override : in std_logic;
        branch_comparator_operand_2_override_val : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        take_branch : out boolean;
        branch_vector : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        branch_vector_abs : out branch_vector_t;
        is_lui : out std_logic;

        -- coprocessor ports
        coproc_en : out std_logic;
        coproc_op : out funct3_t
    );
end decode;

architecture behavioural of decode is
    signal bc_effective_operand_1 : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal bc_effective_operand_2 : std_logic_vector (REGISTER_WIDTH - 1 downto 0);

    -- This has to be gated on the validity of what we just fetched.
    signal branch_cond : boolean := false;
begin
    -- Most of these are combinational. We always drive the outputs, since an invalid input
    -- will drive the valid signal low, which will also cause later stages to NOP/not be
    -- considered in hazard stalls.
    valid <= valid_in;
    alu_op <= get_funct3(instr) when get_opcode(instr) /= OP_LOAD else OP_ADD;
    alu_sub_op <= get_funct7(instr);
    register_file_reg_a_idx <= to_integer(unsigned(get_rs1(instr)));
    register_file_reg_b_idx <= to_integer(unsigned(get_rs2(instr)));
    operand_1 <= register_file_reg_a_data;
    -- Since this is always a register for branch instructions, we will
    -- assume this to be the case unless we're processing an I-type
    -- instruction that overrides it.
    operand_1_addr <= to_integer(unsigned(get_rs1(instr)));
    operand_2_addr <= to_integer(unsigned(get_rs2(instr)));
    register_write_addr <= to_integer(unsigned(get_rd(instr)));
    take_branch <= branch_cond and (valid_in = '1');
    branch_vector_abs <= ABSOLUTE when get_opcode(instr) = OP_JALR else RELATIVE;
    memory_read_unsigned <= get_funct3(instr)(2);
    memory_write_en <= '1' when get_opcode(instr) = OP_STORE else '0';
    is_lui <= '1' when get_opcode(instr) = OP_LUI else '0';

    -- Compute memory values separately to the massive opcode switch to avoid
    -- cluttering it more then it already is.
    process (
        instr
    ) begin
        if get_opcode(instr) = OP_LOAD or get_opcode(instr) = OP_STORE then
            case get_funct3(instr)(1 downto 0) is
                when "00" =>
                    memory_op_width <= BYTE;
                when "01" =>
                    memory_op_width <= HALFWORD;
                when "10" =>
                    memory_op_width <= WORD;
                when others =>
                    memory_op_width <= BYTE;
                    report "Illegal value of funct3 for a load or store found in decode" severity error;
            end case;
        else
            memory_op_width <= BYTE;
        end if;
    end process;

    process (
        branch_comparator_operand_1_override,
        branch_comparator_operand_1_override_val,
        operand_1,
        branch_comparator_operand_2_override,
        branch_comparator_operand_2_override_val,
        operand_2
    ) begin
        if (branch_comparator_operand_1_override = '1') then
            bc_effective_operand_1 <= branch_comparator_operand_1_override_val;
        else
            bc_effective_operand_1 <= operand_1;
        end if;

        if (branch_comparator_operand_2_override = '1') then
            bc_effective_operand_2 <= branch_comparator_operand_2_override_val;
        else
            bc_effective_operand_2 <= operand_2;
        end if;
    end process;

    
    -- Now the big Opcode switch that determines operations.
    process (
        rst,
        instr,
        register_file_reg_b_data,
        alu_op,
        valid_in,
        bc_effective_operand_1,
        bc_effective_operand_2
    )
        variable u_type_immediate : immu_t;
    begin
        register_write_en <= '0';
        coproc_en <= '0';
        coproc_op <= OP_VADD;

        -- coprocessor addition
        coproc_en <= '0';

        case get_opcode(instr) is
            when OP_REG =>
                -- Register to register operation.
                register_write_en <= '1';
                operand_2 <= register_file_reg_b_data;
                opcode_type <= R;
                register_write_src <= ALU;
                branch_cond <= false;
                memory_write_data <= (others => '0');
                memory_write_data_addr <= 0;
                branch_vector <= (others => '0');
            when OP_IMM =>
                register_write_en <= '1';
                operand_2 <= sign_extend(get_imm12(instr), REGISTER_WIDTH);
                opcode_type <= I;
                register_write_src <= ALU;
                branch_cond <= false;
                memory_write_data <= (others => '0');
                memory_write_data_addr <= 0;
                branch_vector <= (others => '0');
            when OP_BRANCH =>
                -- Load the branch comparator and compute the vector, which is highly
                -- fragmented.
                opcode_type <= B;
                register_write_en <= '0';
                memory_write_data <= (others => '0');
                memory_write_data_addr <= 0;
                -- Nothing actually gets written here.
                register_write_src <= ALU;
                operand_2 <= register_file_reg_b_data;

                case alu_op is
                    when B_BEQ =>
                        branch_cond <= bc_effective_operand_1 = bc_effective_operand_2;
                    when B_BNE =>
                        branch_cond <= bc_effective_operand_1 /= bc_effective_operand_2;
                    when B_BLT =>
                        branch_cond <= signed(bc_effective_operand_1) < signed(bc_effective_operand_2);
                    when B_BLTU =>
                        branch_cond <= unsigned(bc_effective_operand_1) < unsigned(bc_effective_operand_2);
                    when B_BGE =>
                        branch_cond <= signed(bc_effective_operand_1) >= signed(bc_effective_operand_2);
                    when B_BGEU =>
                        branch_cond <= unsigned(bc_effective_operand_1) >= unsigned(bc_effective_operand_2);
                    when others =>
                        branch_cond <= false;
                        report "Encountered unknown branch operator " & to_string(alu_op) severity warning;
                end case;
                
                -- TODO if take_branch is true and the branch vector is not aligned to a 4-byte boundary,
                --      an exception should be raised (for now, crash a simulation).
                branch_vector <= sign_extend(get_immb(instr), REGISTER_WIDTH);
            when OP_LOAD =>
                opcode_type <= I;
                register_write_src <= MEM;
                register_write_en <= '1';
                memory_write_data <= (others => '0');
                memory_write_data_addr <= 0;
                branch_cond <= false;
                operand_2 <= sign_extend(get_imm12(instr), REGISTER_WIDTH);
                branch_vector <= (others => '0');
            when OP_STORE =>
                opcode_type <= S;
                branch_cond <= false;
                register_write_en <= '0';
                register_write_src <= ALU;
                memory_write_data <= register_file_reg_b_data;
                memory_write_data_addr <= to_integer(unsigned(get_rs2(instr)));
                operand_2 <= sign_extend(get_imms(instr), REGISTER_WIDTH);
                branch_vector <= (others => '0');
            when OP_JAL =>
                opcode_type <= J;

                register_write_src <= ALU;
                register_write_en <= '1';
                memory_write_data <= (others => '0');
                memory_write_data_addr <= 0;
                operand_2 <= (others => '0');

                branch_cond <= true;
                -- TODO if the branch vector is not aligned to a 4-byte boundary,
                --      an exception should be raised (for now, crash a simulation).
                branch_vector <= sign_extend(get_immj(instr), REGISTER_WIDTH);
            when OP_JALR =>
                opcode_type <= J;

                register_write_src <= ALU;
                register_write_en <= '1';
                memory_write_data <= (others => '0');
                memory_write_data_addr <= 0;
                operand_2 <= (others => '0');

                branch_cond <= true;
                -- TODO if the branch vector is not aligned to a 4-byte boundary,
                --      an exception should be raised (for now, crash a simulation).
                assert false report "JALR called! Setting the branch vector to " & to_string(std_logic_vector(signed(bc_effective_operand_1) + signed(sign_extend(get_imm12(instr) & "0", REGISTER_WIDTH)))) severity warning;
                branch_vector <= std_logic_vector(signed(bc_effective_operand_1) + signed(sign_extend(get_imm12(instr) & "0", REGISTER_WIDTH)));
            when OP_FENCE =>
                -- This doesn't do anything. Ordinarily, it would stall this hart (core) until
                -- any memory alterations were visible to other harts from the perspective of
                -- any subsequent instructions. This doesn't matter here, since there are no
                -- other harts aside from (technically) the co-processor, which is signalled
                -- in the same stage as memory stores.
                branch_cond <= false;
                register_write_en <= '0';
                memory_write_data <= (others => '0');
                memory_write_data_addr <= 0;
                opcode_type <= S;
                branch_vector <= (others => '0');
                operand_2 <= (others => '0');
                register_write_src <= ALU;
            when OP_SYSTEM =>
                -- In our light implementation, we don't provide ECALL or EBREAK, so we'll stub
                -- these. Eventually we will by allowing EBREAK to halt the processor as a breakpoint,
                -- but we will likely leave ECALL as a nop. C compilers should 
                branch_cond <= false;
                register_write_en <= '0';
                memory_write_data <= (others => '0');
                memory_write_data_addr <= 0;
                opcode_type <= S;
                branch_vector <= (others => '0');
                operand_2 <= (others => '0');
                register_write_src <= ALU;
            when OP_LUI =>
                -- This is functionally the same as an immediate ALU operation, albeit with no operand.
                u_type_immediate := get_immu(instr);
                operand_2(operand_2'length - 1 downto operand_2'length - u_type_immediate'length) <= u_type_immediate;
                operand_2(operand_2'length - u_type_immediate'length - 1 downto 0) <= (others => '0');
                branch_cond <= false;
                register_write_en <= '1';
                register_write_src <= ALU;
                memory_write_data <= (others => '0');
                memory_write_data_addr <= 0;
                opcode_type <= U;
                branch_vector <= (others => '0');
            when OP_AUIPC =>
                u_type_immediate := get_immu(instr);
                operand_2(operand_2'length - 1 downto operand_2'length - u_type_immediate'length) <= u_type_immediate;
                operand_2(operand_2'length - u_type_immediate'length - 1 downto 0) <= (others => '0');
                branch_cond <= false;
                register_write_en <= '1';
                register_write_src <= ALU;
                memory_write_data <= (others => '0');
                memory_write_data_addr <= 0;
                opcode_type <= U;
                branch_vector <= (others => '0');
            when OP_COPROC =>
                -- Custom S-type encoding:
                --   src_a = x[rs1]
                --   src_b = x[rs2] (or the VSCALE scalar)
                --   dest  = x[rs1] + sext(imm_S)
                branch_cond <= false;
                branch_vector <= (others => '0');
                register_write_en <= '0';
                register_write_src <= ALU;
                coproc_en <= '1';
                coproc_op <= get_funct3(instr);
                operand_2 <= sign_extend(get_imms(instr), REGISTER_WIDTH);
                memory_write_data <= register_file_reg_b_data;
                memory_write_data_addr <= to_integer(unsigned(get_rs2(instr)));
                opcode_type <= S;

                assert rst = '1' or valid_in = '0' or
                       get_funct3(instr) = OP_VADD or
                       get_funct3(instr) = OP_VSCALE or
                       get_funct3(instr) = OP_VCLIP
                    report "Encountered illegal coprocessor funct3 " &
                           to_string(get_funct3(instr))
                    severity failure;
            when others =>
                -- TODO
                branch_cond <= false;
                memory_write_data <= (others => '0');
                memory_write_data_addr <= 0;
                opcode_type <= I;
                branch_vector <= (others => '0');
                register_write_src <= ALU;
                -- This shouldn't happen in practice. It does however happen if this stage is mistakenly forwarded,
                -- upon which the humerous constant there is easy to identify in a simulation readout.
                operand_2 <= X"DEADBEEF";
                assert rst = '1' or valid_in = '0'
                    report "Encountered unimplemented opcode " & to_string(get_opcode(instr))
                    severity failure;
                null;
        end case;
    end process;

end architecture;
