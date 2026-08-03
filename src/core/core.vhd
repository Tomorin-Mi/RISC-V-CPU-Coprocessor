-- RISC-V Core.
--  - Written by z5488646 for the UNSW COMP3211 Design Project, 2026 T2.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;

entity core is
    port (
        clk : in std_logic;
        rst : in std_logic;
        -- Synchronous CPU clock enable.  The coprocessor deliberately keeps
        -- running after a dispatched operation while the CPU is paused.
        clk_en : in std_logic := '1';
        instr_mem_addr : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        instr_mem_data : in std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0);
        instr_mem_valid : in std_logic;
        data_mem_addr : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        data_mem_data : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        data_mem_valid : in std_logic;
        data_mem_write_en : out std_logic;
        data_mem_write_data : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        data_mem_write_width : out natural range 1 to 4;

        coproc_mem_addr       : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        coproc_mem_read_data  : in  std_logic_vector (7 downto 0) := (others => '0');
        coproc_mem_write_en   : out std_logic;
        coproc_mem_write_data : out std_logic_vector (7 downto 0)
    );
end core;

architecture behavioural of core is
    constant IF_ID_RESET : if_id_reg_t := (
        valid => '0',
        instruction => (others => '0'),
        instruction_pc => RESET_VECTOR
    );

    constant ID_EX_RESET : id_ex_reg_t := (
        valid => '0',
        opcode_type => R,
        operand_1 => (others => '0'),
        operand_2 => (others => '0'),
        operand_1_addr => 0,
        operand_2_addr => 0,
        mem_write_addr => 0,
        register_write_en => '0',
        alu_op => (others => '0'),
        alu_sub_op => (others => '0'),
        register_write_addr => 0,
        register_write_src => ALU,
        instr_pc => RESET_VECTOR,
        memory_write_en => '0',
        memory_op_width => BYTE,
        memory_read_unsigned => '0',
        memory_write_data => (others => '0'),
        is_lui => '0',
        coproc_en => '0',
        coproc_op => (others => '0')
    );

    constant EX_MEM_RESET : ex_mem_reg_t := (
        valid => '0',
        register_write_value => (others => '0'),
        register_write_en => '0',
        register_write_src => ALU,
        register_write_addr => 0,
        memory_write_en => '0',
        memory_op_width => BYTE,
        memory_read_unsigned => '0',
        memory_write_data => (others => '0'),
        coproc_en => '0',
        coproc_op => (others => '0'),
        coproc_src_a => (others => '0')
    );

    constant MEM_WB_RESET : mem_wb_reg_t := (
        valid => '0',
        register_write_value => (others => '0'),
        register_write_src => ALU,
        register_write_en => '0',
        memory_write_value => (others => '0'),
        register_write_addr => 0
    );

    signal pc : std_logic_vector (REGISTER_WIDTH - 1 downto 0) := RESET_VECTOR;
    signal core_data_mem_write_en : std_logic;
    signal coproc_busy : std_logic;
    signal coproc_dispatch : std_logic;

    signal if_id_reg : if_id_reg_t := IF_ID_RESET;
    signal if_id_out : if_id_reg_t := IF_ID_RESET;
    signal id_ex_reg : id_ex_reg_t := ID_EX_RESET;
    signal id_ex_out : id_ex_reg_t := ID_EX_RESET;
    signal ex_mem_reg : ex_mem_reg_t := EX_MEM_RESET;
    signal ex_mem_out : ex_mem_reg_t := EX_MEM_RESET;
    signal mem_wb_reg : mem_wb_reg_t := MEM_WB_RESET;
    signal mem_wb_out : mem_wb_reg_t := MEM_WB_RESET;

    -- Register file mappings. The read lines are driven/read by the decoder,
    -- and the write lines by the writeback unit.
    signal register_file_reg_a_addr     : natural range 0 to (X_REG_COUNT - 1);
    signal register_file_reg_b_addr     : natural range 0 to (X_REG_COUNT - 1);
    signal register_file_reg_a_data     : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal register_file_reg_b_data     : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal register_file_reg_write_addr : natural range 0 to (X_REG_COUNT - 1);
    signal register_file_reg_write_en   : std_logic;
    signal register_file_reg_write_data : std_logic_vector (REGISTER_WIDTH - 1 downto 0);

    -- Forwarding unit mappings, including multiplexer abstractions for certain
    -- values in the ID/EX interstage register.
    signal effective_operand_1     : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal effective_operand_2     : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal effective_mem_write     : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal operand_1_override_val  : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal operand_2_override_val  : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal mem_write_override_val  : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal operand_1_hazard        : std_logic;
    signal operand_2_hazard        : std_logic;
    signal mem_write_hazard        : std_logic;

    -- The decode stage gets its own forwarding unit, and has a stall signal.
    signal operand_1_branch_hazard              : std_logic;
    signal operand_2_branch_hazard              : std_logic;
    signal operand_1_branch_hazard_override_val : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal operand_2_branch_hazard_override_val : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    -- TODO retype to boolean
    signal branch_stall                         : std_logic;

    -- Bubbling here is accomplished via validity signals. There are a few instances
    -- where this can occur:
    --  - A branch is about to be taken,
    --  - A branch is stalled waiting for a load,
    --  - (Eventually) non-combinational fetch and memory are busy and can't take new inputs.
    signal fetch_validity_candidate : std_logic;
    signal decode_validity_candidate : std_logic;

    -- Branch comparator mappings.
    signal take_branch   : boolean;
    signal branch_vector : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal decoded_branch_vector : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal branch_vector_type : branch_vector_t;

    component register_file is
        port (
            clk                 : in  std_logic;
            rst                 : in  std_logic;
            register_a_addr     : in  natural range 0 to (X_REG_COUNT - 1);
            register_b_addr     : in  natural range 0 to (X_REG_COUNT - 1);
            register_write_addr : in  natural range 0 to (X_REG_COUNT - 1);
            register_write_en   : in  std_logic;
            register_write_data : in  std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            register_a_data     : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            register_b_data     : out std_logic_vector (REGISTER_WIDTH - 1 downto 0)
        );
    end component;

    component forwarding_unit is
        port (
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
    end component;

    component branch_forwarding_unit is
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
    end component;

    component fetch is
        port (
            pc : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            instr_mem_addr_bus : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            instr_mem_data_bus : in std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0);
            instr_mem_valid : in std_logic;
            instr : out std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0);
            instr_pc : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            valid : out std_logic
        );
    end component;

    component decode is
        port (
            rst : in std_logic;
            instr : in std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0);
            valid_in : in std_logic;
            register_file_reg_a_idx : out natural range 0 to (X_REG_COUNT - 1);
            register_file_reg_b_idx : out natural range 0 to (X_REG_COUNT - 1);
            register_file_reg_a_data : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            register_file_reg_b_data : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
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
            branch_comparator_operand_1_override : in std_logic;
            branch_comparator_operand_1_override_val : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            branch_comparator_operand_2_override : in std_logic;
            branch_comparator_operand_2_override_val : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            take_branch : out boolean;
            branch_vector : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            branch_vector_abs : out branch_vector_t;
            is_lui : out std_logic;
            coproc_en : out std_logic;
            coproc_op : out funct3_t
        );
    end component;

    component execute is
        port (
            rst : in std_logic;
            valid_in : in std_logic;
            instr_type : in insfam_t;
            operand_1 : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
            operand_2 : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
            pc : in std_logic_vector(REGISTER_WIDTH - 1 downto 0);
            alu_op : in funct3_t;
            alu_sub_op : in funct7_t;
            register_write_en_in : in std_logic;
            register_write_addr_in : in natural range 0 to (X_REG_COUNT - 1);
            register_write_src_in : in writeback_source_t;
            memory_write_en_in : in std_logic;
            memory_op_width_in : in memory_op_width_t;
            memory_read_unsigned_in : in std_logic;
            memory_write_data_in : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            valid : out std_logic;
            register_write_value : out std_logic_vector(REGISTER_WIDTH - 1 downto 0);
            register_write_en : out std_logic;
            register_write_addr : out natural range 0 to (X_REG_COUNT - 1);
            register_write_src : out writeback_source_t;
            memory_write_en : out std_logic;
            memory_op_width : out memory_op_width_t;
            memory_read_unsigned : out std_logic;
            memory_write_data : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            is_lui : in std_logic;
            coproc_en_in : in std_logic;
            coproc_op_in : in funct3_t;
            coproc_en : out std_logic;
            coproc_op : out funct3_t;
            coproc_src_a : out std_logic_vector(REGISTER_WIDTH - 1 downto 0)
        );
    end component;

    component memory is
        port (
            valid_in : std_logic;
            register_write_value_in : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            register_write_src_in : in writeback_source_t;
            register_write_en_in : in std_logic;
            register_write_addr_in : in natural range 0 to X_REG_COUNT - 1;
            data_mem_addr : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            data_mem_data : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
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
            -- Potentially meaningless value passed in from EX.
            register_write_value : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            register_write_src : out writeback_source_t;
            register_write_en : out std_logic;
            register_write_addr : out natural range 0 to X_REG_COUNT - 1;
            valid : out std_logic
        );
    end component;

    component writeback is
        port (
            valid_in : in std_logic;
            writeback_source : in writeback_source_t;
            register_write_en : in std_logic;
            register_write_addr : in natural range 0 to X_REG_COUNT - 1;
            execute_write_value : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            memory_write_value : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);

            write_en : out std_logic;
            write_addr : out natural range 0 to X_REG_COUNT - 1;
            write_data : out std_logic_vector (REGISTER_WIDTH - 1 downto 0)
        );
    end component;

    component coprocessor is
        port (
            clk : in std_logic;
            rst : in std_logic;
            en : in std_logic;
            op : in funct3_t;
            src_a : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            src_b : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            dest : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            mem_addr : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            mem_read_data : in std_logic_vector (7 downto 0);
            mem_write_en : out std_logic;
            mem_write_data : out std_logic_vector (7 downto 0);
            busy : out std_logic
        );
    end component;
begin
    pc_proc: process (clk, rst) begin
        if rst = '1' then
            pc <= RESET_VECTOR;
        elsif rising_edge(clk) and clk_en = '1' then
            if not (?? branch_stall) then
                if take_branch then
                    -- While this should be a case statement to explicitly fail a simulation
                    -- if it maps to anything outside this type, this may cause a synthesizer
                    -- to hallucinate that it's got more then two types. We'll leave it as an
                    -- if condition for now, and swap it when needed (e.g., interrupts or
                    -- exceptions).
                    if branch_vector_type = RELATIVE then
                        -- The branch vector is signed, albeit thanks to two's complement
                        -- this should be fine.
                        pc <= std_logic_vector(unsigned(if_id_reg.instruction_pc) + unsigned(branch_vector));
                    else
                        pc <= branch_vector;
                    end if;
                else
                    pc <= std_logic_vector(unsigned(pc) + 4);
                end if;
            end if;
        end if;
    end process;

    -- This is declared outside of the decode component to make verifying
    -- the decoder easier.
    register_file_inst: register_file port map (
        clk => clk,
        rst => rst,
        register_a_addr => register_file_reg_a_addr,
        register_b_addr => register_file_reg_b_addr,
        register_write_addr => register_file_reg_write_addr,
        register_write_en => register_file_reg_write_en and clk_en,
        register_write_data => register_file_reg_write_data,
        register_a_data => register_file_reg_a_data,
        register_b_data => register_file_reg_b_data
    );

    forwarding_unit_inst: forwarding_unit port map (
        mem_register_write_addr => ex_mem_reg.register_write_addr,
        mem_register_alu_write_val => ex_mem_reg.register_write_value,
        mem_register_mem_write_val => mem_wb_out.memory_write_value,
        mem_register_write_en => ex_mem_reg.register_write_en,
        mem_register_write_src => ex_mem_reg.register_write_src,
        mem_valid => ex_mem_reg.valid,
        wb_register_write_addr => mem_wb_reg.register_write_addr,
        wb_register_alu_write_val => mem_wb_reg.register_write_value,
        wb_register_mem_write_val => mem_wb_reg.memory_write_value,
        wb_register_write_en => mem_wb_reg.register_write_en,
        wb_register_write_src => mem_wb_reg.register_write_src,
        wb_valid => mem_wb_reg.valid,
        ex_operand_1_addr => id_ex_reg.operand_1_addr,
        ex_operand_2_addr => id_ex_reg.operand_2_addr,
        mem_write_addr => id_ex_reg.mem_write_addr,
        ex_insn_type => id_ex_reg.opcode_type,
        operand_1_hazard => operand_1_hazard,
        operand_2_hazard => operand_2_hazard,
        mem_write_hazard => mem_write_hazard,
        operand_1_override_val => operand_1_override_val,
        operand_2_override_val => operand_2_override_val,
        mem_write_hazard_override_val => mem_write_override_val
    );

    branch_forwarding_unit_inst: branch_forwarding_unit port map (
        instr => if_id_reg.instruction,
        ex_register_write_addr => ex_mem_out.register_write_addr,
        ex_register_alu_write_val => ex_mem_out.register_write_value,
        ex_register_write_en => ex_mem_out.register_write_en,
        ex_register_write_src => ex_mem_out.register_write_src,
        ex_valid => ex_mem_out.valid,
        mem_register_write_addr => ex_mem_reg.register_write_addr,
        mem_register_alu_write_val => ex_mem_reg.register_write_value,
        mem_register_mem_write_val => mem_wb_out.memory_write_value,
        mem_register_write_en => ex_mem_reg.register_write_en,
        mem_register_write_src => ex_mem_reg.register_write_src,
        mem_valid => ex_mem_reg.valid,
        wb_register_write_addr => mem_wb_reg.register_write_addr,
        wb_register_alu_write_val => mem_wb_reg.register_write_value,
        wb_register_mem_write_val => mem_wb_reg.memory_write_value,
        wb_register_write_en => mem_wb_reg.register_write_en,
        wb_register_write_src => mem_wb_reg.register_write_src,
        wb_valid => mem_wb_reg.valid,
        operand_1_hazard => operand_1_branch_hazard,
        operand_2_hazard => operand_2_branch_hazard,
        operand_1_override_val => operand_1_branch_hazard_override_val,
        operand_2_override_val => operand_2_branch_hazard_override_val,
        branch_stall => branch_stall
    );

    operand_1_mux: process (operand_1_hazard, id_ex_reg.operand_1, operand_1_override_val) begin
        if ?? operand_1_hazard then
            effective_operand_1 <= operand_1_override_val;
        else
            effective_operand_1 <= id_ex_reg.operand_1;
        end if;
    end process;

    operand_2_mux: process (operand_2_hazard, id_ex_reg.operand_2, operand_2_override_val) begin
        if ?? operand_2_hazard then
            effective_operand_2 <= operand_2_override_val;
        else
            effective_operand_2 <= id_ex_reg.operand_2;
        end if;
    end process;

    mem_write_mux: process (mem_write_hazard, id_ex_reg.memory_write_data, mem_write_override_val) begin
        if ?? mem_write_hazard then
            effective_mem_write <= mem_write_override_val;
        else
            effective_mem_write <= id_ex_reg.memory_write_data;
        end if;
    end process;

    fetch_inst: fetch port map (
        pc => pc,
        instr_mem_data_bus => instr_mem_data,
        instr_mem_addr_bus => instr_mem_addr,
        instr_mem_valid => instr_mem_valid,
        instr => if_id_out.instruction,
        instr_pc => if_id_out.instruction_pc,
        valid => fetch_validity_candidate
    );

    fetch_out_validity_mux: process (fetch_validity_candidate, take_branch, branch_stall) begin
        if take_branch or (?? branch_stall) then
            if_id_out.valid <= '0';
        else
            if_id_out.valid <= fetch_validity_candidate;
        end if;
    end process;

    fetch_clock: process (rst, clk, if_id_out) begin
        if rst = '1' then
            if_id_reg <= IF_ID_RESET;
        elsif rising_edge(clk) and clk_en = '1' and not (?? branch_stall) then
            if_id_reg <= if_id_out;
        end if;
    end process;

    decode_inst: decode port map (
        rst => rst,
        instr => if_id_reg.instruction,
        valid_in => if_id_reg.valid,
        register_file_reg_a_idx => register_file_reg_a_addr,
        register_file_reg_b_idx => register_file_reg_b_addr,
        register_file_reg_a_data => register_file_reg_a_data,
        register_file_reg_b_data => register_file_reg_b_data,
        valid => decode_validity_candidate,
        opcode_type => id_ex_out.opcode_type,
        operand_1 => id_ex_out.operand_1,
        operand_2 => id_ex_out.operand_2,
        operand_1_addr => id_ex_out.operand_1_addr,
        operand_2_addr => id_ex_out.operand_2_addr,
        register_write_en => id_ex_out.register_write_en,
        alu_op => id_ex_out.alu_op,
        alu_sub_op => id_ex_out.alu_sub_op,
        register_write_addr => id_ex_out.register_write_addr,
        register_write_src => id_ex_out.register_write_src,
        memory_write_en => id_ex_out.memory_write_en,
        memory_op_width => id_ex_out.memory_op_width,
        memory_read_unsigned => id_ex_out.memory_read_unsigned,
        memory_write_data => id_ex_out.memory_write_data,
        memory_write_data_addr => id_ex_out.mem_write_addr,
        branch_comparator_operand_1_override => operand_1_branch_hazard,
        branch_comparator_operand_1_override_val => operand_1_branch_hazard_override_val,
        branch_comparator_operand_2_override => operand_2_branch_hazard,
        branch_comparator_operand_2_override_val => operand_2_branch_hazard_override_val,
        take_branch => take_branch,
        branch_vector => decoded_branch_vector,
        -- TODO rename - this one's unclear.
        branch_vector_abs => branch_vector_type,
        is_lui => id_ex_out.is_lui,
        coproc_en => id_ex_out.coproc_en,
        coproc_op => id_ex_out.coproc_op
    );

    -- Every RV32I control-transfer target is at least two-byte aligned.  Mask
    -- bit zero with one driver rather than resolving two drivers on the bus.
    branch_vector <= decoded_branch_vector(REGISTER_WIDTH - 1 downto 1) & '0';
    id_ex_out.instr_pc <= if_id_reg.instruction_pc;

    decode_out_validity_mux: process (decode_validity_candidate, branch_stall) begin
        if (?? branch_stall) then
            id_ex_out.valid <= '0';
        else
            id_ex_out.valid <= decode_validity_candidate;
        end if;
    end process;

    decode_clock: process (rst, clk, id_ex_out) begin
        if rst = '1' then
            id_ex_reg <= ID_EX_RESET;
        elsif rising_edge(clk) and clk_en = '1' then
            id_ex_reg <= id_ex_out;
        end if;
    end process;

    execute_inst: execute port map (
        rst => rst,
        valid_in => id_ex_reg.valid,
        instr_type => id_ex_reg.opcode_type,
        operand_1 => effective_operand_1,
        operand_2 => effective_operand_2,
        pc => id_ex_reg.instr_pc,
        alu_op => id_ex_reg.alu_op,
        alu_sub_op => id_ex_reg.alu_sub_op,
        register_write_en_in => id_ex_reg.register_write_en,
        register_write_addr_in => id_ex_reg.register_write_addr,
        register_write_src_in => id_ex_reg.register_write_src,
        memory_write_en_in => id_ex_reg.memory_write_en,
        memory_op_width_in => id_ex_reg.memory_op_width,
        memory_read_unsigned_in => id_ex_reg.memory_read_unsigned,
        memory_write_data_in => effective_mem_write,
        valid => ex_mem_out.valid,
        register_write_value => ex_mem_out.register_write_value,
        register_write_en => ex_mem_out.register_write_en,
        register_write_addr => ex_mem_out.register_write_addr,
        register_write_src => ex_mem_out.register_write_src,
        memory_write_en => ex_mem_out.memory_write_en,
        memory_op_width => ex_mem_out.memory_op_width,
        memory_read_unsigned => ex_mem_out.memory_read_unsigned,
        memory_write_data => ex_mem_out.memory_write_data,
        is_lui => id_ex_reg.is_lui,
        coproc_en_in => id_ex_reg.coproc_en,
        coproc_op_in => id_ex_reg.coproc_op,
        coproc_en => ex_mem_out.coproc_en,
        coproc_op => ex_mem_out.coproc_op,
        coproc_src_a => ex_mem_out.coproc_src_a
    );

    execute_clock: process (rst, clk, ex_mem_out) begin
        if rst = '1' then
            ex_mem_reg <= EX_MEM_RESET;
        elsif rising_edge(clk) and clk_en = '1' then
            ex_mem_reg <= ex_mem_out;
        end if;
    end process;

    memory_inst: memory port map (
        valid_in => ex_mem_reg.valid,
        register_write_value_in => ex_mem_reg.register_write_value,
        register_write_src_in => ex_mem_reg.register_write_src,
        register_write_en_in => ex_mem_reg.register_write_en,
        register_write_addr_in => ex_mem_reg.register_write_addr,
        data_mem_addr => data_mem_addr,
        data_mem_data => data_mem_data,
        data_mem_valid => data_mem_valid,
        data_mem_write_en => core_data_mem_write_en,
        data_mem_write_data => data_mem_write_data,
        data_mem_write_width => data_mem_write_width,
        memory_addr => ex_mem_reg.register_write_value,
        memory_write_data => ex_mem_reg.memory_write_data,
        memory_operation_width => ex_mem_reg.memory_op_width,
        memory_write_en => ex_mem_reg.memory_write_en,
        memory_read_result => mem_wb_out.memory_write_value,
        memory_read_unsigned => ex_mem_reg.memory_read_unsigned,
        register_write_value => mem_wb_out.register_write_value,
        register_write_src => mem_wb_out.register_write_src,
        register_write_en => mem_wb_out.register_write_en,
        register_write_addr => mem_wb_out.register_write_addr,
        valid => mem_wb_out.valid
    );

    memory_clock: process (rst, clk, mem_wb_out) begin
        if rst = '1' then
            mem_wb_reg <= MEM_WB_RESET;
        elsif rising_edge(clk) and clk_en = '1' then
            mem_wb_reg <= mem_wb_out;
        end if;
    end process;

    writeback_inst: writeback port map (
        valid_in => mem_wb_reg.valid,
        writeback_source => mem_wb_reg.register_write_src,
        register_write_en => mem_wb_reg.register_write_en,
        register_write_addr => mem_wb_reg.register_write_addr,
        execute_write_value => mem_wb_reg.register_write_value,
        memory_write_value => mem_wb_reg.memory_write_value,
        write_en => register_file_reg_write_en,
        write_addr => register_file_reg_write_addr,
        write_data => register_file_reg_write_data 
    );

    -- Pausing the CPU must not leave a store asserted on the shared memory.
    data_mem_write_en <= core_data_mem_write_en and clk_en;

    -- The EX/MEM validity bit makes dispatch a one-cycle pulse during normal
    -- execution.  busy prevents a second request from being silently accepted.
    coproc_dispatch <= ex_mem_reg.coproc_en and ex_mem_reg.valid and
                       clk_en and not coproc_busy;

    assert not (ex_mem_reg.coproc_en = '1' and ex_mem_reg.valid = '1' and
                clk_en = '1' and coproc_busy = '1')
        report "CPU dispatched a coprocessor instruction while the coprocessor was busy"
        severity failure;

    coprocessor_inst: coprocessor port map (
        clk => clk,
        rst => rst,
        en => coproc_dispatch,
        op => ex_mem_reg.coproc_op,
        src_a => ex_mem_reg.coproc_src_a,
        src_b => ex_mem_reg.memory_write_data,
        dest => ex_mem_reg.register_write_value,
        mem_addr => coproc_mem_addr,
        mem_read_data => coproc_mem_read_data,
        mem_write_en => coproc_mem_write_en,
        mem_write_data => coproc_mem_write_data,
        busy => coproc_busy
    );
end architecture;
