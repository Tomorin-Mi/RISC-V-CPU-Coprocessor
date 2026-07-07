-- Very basic test bench.
--  - Written by z5488646 for the UNSW COMP3211 Design Project, 2026 T2.

-- This assumes the following works:
--  - ADDIU works as expected,
--  - ADDU works as expected,
--  - JAL works as expected,
--  - BEQ works as expected.

-- The purpose of this test bench is to ensure the processor is at least functional enough to run the RISC-V compliance tests, that
-- being the basic RV32I tests only.

-- If writing additional tests, ensure that the blank entries in emulated memory are filled with ADDI $0, $0, 0 (a NOP), or that
-- instructions beyond those you wish to use in the test will drive the imem_valid signal low, which will prevent them from being
-- executed or triggering certain assertions.

-- These can be copy-pasted and filled in for each instruction format. It will do for now until a function is written to generate these:
--     I-type:
--         "000000000000" & "00000" & "000" & "00000" & "0000000"
--     R-type:
--         "0000000" & "00000" & "00000" & "000" & "00000" & "0000000"
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.numeric_std_unsigned.all;

use work.riscv.all;
use work.implementation.all;
-- use work.combinational_instruction_memory.all;

library vunit_lib;
context vunit_lib.vunit_context;

entity introductory_tb is
    generic (runner_cfg : string);
end introductory_tb;

architecture tb of introductory_tb is
    component core
        port (
            clk : in std_logic;
            rst : in std_logic;
            instr_mem_addr : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            instr_mem_data : in std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0);
            instr_mem_valid : in std_logic
        );
    end component;

    signal clk : std_logic := '0';
    constant CLOCK_PERIOD : time := 10 ns;
    signal rst : std_logic := '1';

    signal imem_addr : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal imem_data : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0);
    signal imem_valid : std_logic;

    type mem_array is array (0 to 63) of std_logic_vector(31 downto 0);
    signal instr_mem_array : mem_array;

    signal reg_file_spy : regfile_arr_t;
begin
    clock_proc: process begin
        loop
            wait for CLOCK_PERIOD / 2;
            clk <= not clk;
        end loop;
    end process;

    mem_proc: process (imem_addr, instr_mem_array)
        variable valid : std_logic := '0';
    begin
        valid := '1' when (0 <= unsigned(imem_addr(REGISTER_WIDTH - 2 downto 2)) and unsigned(imem_addr(REGISTER_WIDTH - 2 downto 2)) <= 15) else '0';
        -- imem_data <= emu_mem.get_memory((others => '0'));
        imem_valid <= valid;

        if ?? valid then
            imem_data <= instr_mem_array(to_integer(unsigned(imem_addr(REGISTER_WIDTH - 2 downto 2))));
        else
            imem_data <= (others => '0');
        end if;
    end process;

    uut: core port map (
        clk => clk,
        rst => rst,
        instr_mem_addr => imem_addr,
        instr_mem_data => imem_data,
        instr_mem_valid => imem_valid
    );

    -- VHDL-2008 allows us to directly inspect the register file. This test bench should be the only
    -- one where this is necesary - other test benches assume the core is a black box.
    reg_file_spy <= << signal .introductory_tb.uut.register_file_inst.regfile_arr : regfile_arr_t >>;
    
    main: process begin
        test_runner_setup(runner, runner_cfg);
        
        while test_suite loop
            if run("ADDI works as expected") then
                instr_mem_array <= (
                    "00000000010100000000000010010011",
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait for CLOCK_PERIOD * 5;

                check_equal(
                    unsigned(reg_file_spy(1)),
                    5,
                    "Register mismatch"
                );
            end if;

            if run("ADDI writes to different registers") then
                instr_mem_array <= (
                    "00000000010100000000000010010011",
                    "00000000010100000000000100010011",
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait for CLOCK_PERIOD * 6;

                check_equal(
                    unsigned(reg_file_spy(1)),
                    5,
                    "Register mismatch"
                );
                check_equal(
                    unsigned(reg_file_spy(2)),
                    5,
                    "Register mismatch"
                );
            end if;

            if run("Writes to the zero register are ignored") then
                instr_mem_array <= (
                    "00000000010100000000000000010011",
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait for CLOCK_PERIOD * 5;

                check_equal(
                    unsigned(reg_file_spy(0)),
                    0,
                    "Register mismatch"
                );
            end if;

            if run("ADDI performs sign extension") then
                instr_mem_array <= (
                    "11111111101100000000000010010011",
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait for CLOCK_PERIOD * 5;

                check_equal(
                    signed(reg_file_spy(1)),
                    -5,
                    "Register mismatch"
                );
            end if;

            if run("ADD works without hazards") then
                -- We will allow two ADDIs to run to completion before queueing ADD, which
                -- avoids a hazard if they are not being detected.
                instr_mem_array <= (
                    "00000000010100000000000010010011",
                    "00000000101000000000000100010011",
                    "00000000000000000000000000010011",
                    "00000000000000000000000000010011",
                    "00000000000000000000000000010011",
                    "00000000000000000000000000010011",
                    "00000000001000001000000110110011",
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait for CLOCK_PERIOD * 6;

                check_equal(
                    unsigned(reg_file_spy(1)),
                    5,
                    "Register mismatch"
                );

                check_equal(
                    unsigned(reg_file_spy(2)),
                    10,
                    "Register mismatch"
                );

                wait for CLOCK_PERIOD * 6;

                check_equal(
                    unsigned(reg_file_spy(3)),
                    15,
                    "Register mismatch"
                );
            end if;

            if run("ADDI works with hazards") then
                -- Three consecutive ADDs. The result of the final ADD will be zero
                -- if a textbook pipeline is used and forwarding or stalling is not
                -- implemented yet. To avoid timing problems between the two approaches,
                -- this does not wait a fixed number of cycles, instead waiting until
                -- it spots the write to register zero in the writeback register.
                instr_mem_array <= (
                    "00000000010100000000000010010011",
                    "00000000101000000000000100010011",
                    "00000000001000001000000110110011",
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                -- Ah yes, nice clean syntax.
                wait until (?? << signal .introductory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_en) and << signal .introductory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_addr = 0 for CLOCK_PERIOD * 10;

                wait until falling_edge(clk);

                check_equal(
                    unsigned(reg_file_spy(1)),
                    5,
                    "Register mismatch"
                );

                check_equal(
                    unsigned(reg_file_spy(2)),
                    10,
                    "Register mismatch"
                );

                check_equal(
                    unsigned(reg_file_spy(3)),
                    15,
                    "Register mismatch"
                );
            end if;

            if run("ADDI works with consecutive hazards") then
                -- Add 5 as an immediate into x1, then add x1 to itself 3 times.
                -- This should result in 40.
                instr_mem_array <= (
                    "00000000010100000000000010010011",
                    "00000000000100001000000010110011",
                    "00000000000100001000000010110011",
                    "00000000000100001000000010110011",
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                -- Ah yes, nice clean syntax.
                wait until (?? << signal .introductory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_en) and << signal .introductory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_addr = 0 for CLOCK_PERIOD * 10;

                wait until falling_edge(clk);

                check_equal(
                    unsigned(reg_file_spy(1)),
                    40,
                    "Register mismatch"
                );
            end if;

            if run("Other ALU instructions - immediates") then
                -- Run a bunch of different ALU operations, assuming that the hazard forwarding system works.
                instr_mem_array <= (
                    "00000000010100000000000010010011",  -- Load 5 into register 1
                    "11111111101100000000000100010011",  -- Load -5 into register 2
                    "00000000001000001001000110010011",  -- SLL: $x1 << 2 -> $x3 (== 20)
                    "00000000101000001010001000010011",  -- SLT: $x1 < 10 -> $x4 (== 1)
                    "00000000000100010010001010010011",  -- SLT: $x2 < 1 -> $x5 (== 1)
                    "00000000000100010011001100010011",  -- SLTU: $x2 < 1 -> $x6 (== 0)
                    "00000000000100001100001110010011",  -- XOR: $x1 xor 1 -> $x7 (== 4)
                    "00000000000100001101010000010011",  -- SRL: $x1 >> 1 -> $x8 (== 2)
                    "00000000000100010101010010010011",  -- SRL: $x2 >> 1 -> $x9 (== 2147483645)
                    "01000000000100010101010100010011",  -- SRA: $x2 >> 1 -> $x10 (== -3)
                    "00000000101100001110010110010011",  -- OR: $x1 | 11 -> $x11 (== 15)
                    "00000000010000001111011000010011",  -- AND: $x1 & 4 -> $x12 (== 4)
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                -- Ah yes, nice clean syntax.
                wait until (?? << signal .introductory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_en) and << signal .introductory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_addr = 0 for CLOCK_PERIOD * 20; -- 16;
                wait until falling_edge(clk);

                check_equal(
                    unsigned(reg_file_spy(1)),
                    5,
                    "Register mismatch for x1 (setup)"
                );

                check_equal(
                    signed(reg_file_spy(2)),
                    -5,
                    "Register mismatch for x2 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(3)),
                    20,
                    "Register mismatch for x3 (left shift)"
                );

                check_equal(
                    unsigned(reg_file_spy(4)),
                    1,
                    "Register mismatch for x4 (set less than, unsigned input)"
                );

                check_equal(
                    unsigned(reg_file_spy(5)),
                    1,
                    "Register mismatch for x5 (set less than, signed input)"
                );

                check_equal(
                    unsigned(reg_file_spy(6)),
                    0,
                    "Register mismatch for x6 (set less than unsigned)"
                );

                check_equal(
                    unsigned(reg_file_spy(7)),
                    4,
                    "Register mismatch for x7 (xor)"
                );

                check_equal(
                    unsigned(reg_file_spy(8)),
                    2,
                    "Register mismatch for x8 (right shift)"
                );

                check_equal(
                    unsigned(reg_file_spy(9)),
                    2147483645,
                    "Register mismatch for x9 (right shift)"
                );

                check_equal(
                    signed(reg_file_spy(10)),
                    -3,
                    "Register mismatch for x10 (arithmetic right shift)"
                );

                check_equal(
                    unsigned(reg_file_spy(11)),
                    15,
                    "Register mismatch for x11 (or)"
                );

                check_equal(
                    unsigned(reg_file_spy(12)),
                    4,
                    "Register mismatch for x12 (and)"
                );
            end if;
        end loop;

        test_runner_cleanup(runner);
    end process;
end architecture;