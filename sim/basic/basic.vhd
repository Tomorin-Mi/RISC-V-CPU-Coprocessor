-- Very basic test bench.
--  - Written by z5488646 for the UNSW COMP3211 Design Project, 2026 T2.

-- This assumes the following works:
--  - ADDIU works as expected,
--  - ADDU works as expected,
--  - JAL works as expected,
--  - BEQ works as expected.

-- The purpose of this test bench is to ensure the processor is at least functional enough to run the RISC-V compliance tests, that
-- being the basic RV32I tests only, and some basic compiled C code.

-- TODO port this test bench to use EBREAK to signal end of tests.

-- If writing additional tests, ensure that the blank entries in emulated memory are filled with ADDI $0, $0, 0 (a NOP), or that
-- instructions beyond those you wish to use in the test will drive the imem_valid signal low, which will prevent them from being
-- executed or triggering certain assertions.

-- These can be copy-pasted and filled in for each instruction format. It will do for now until a function is written to generate these:
--     I-type:
--         "000000000000" & "00000" & "000" & "00000" & "0010011"
--     R-type:
--         "0000000" & "00000" & "00000" & "000" & "00000" & "0110011"
--     B-type:
--         "0" & "000000" & "00000" & "00000" & "000" & "0000" & "0" & "1100011"
--     J-type (JAL only, JALR has opcode 1100111 and uses the I-type format):
--         "0" & "0000000000" & "1" & "00000001" & "01000" & "1101111"
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.numeric_std_unsigned.all;

use work.riscv.all;
use work.implementation.all;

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
        valid := '1' when (0 <= unsigned(imem_addr(REGISTER_WIDTH - 2 downto 2)) and unsigned(imem_addr(REGISTER_WIDTH - 2 downto 2)) <= 63) else '0';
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
            
            if run("Writes targeting x0 are not forwarded to operand 1") then
                instr_mem_array <= (
                    "00000000011100000000000000010011",  -- ADDI x0, x0, 7
                    "00000000000100000000000100010011",  -- ADDI x2, x0, 1
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait for CLOCK_PERIOD * 7;

                check_equal(
                    unsigned(reg_file_spy(2)),
                    1,
                    "x0 write was incorrectly forwarded to operand 1"
                );
            end if;

            if run("Writes targeting x0 are not forwarded to operand 2") then
                instr_mem_array <= (
                    "00000000010100000000000010010011",  -- ADDI x1, x0, 5
                    "00000000011100000000000000010011",  -- ADDI x0, x0, 7
                    "00000000000000001000000100110011",  -- ADD x2, x1, x0
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait for CLOCK_PERIOD * 8;

                check_equal(
                    unsigned(reg_file_spy(2)),
                    5,
                    "x0 write was incorrectly forwarded to operand 2"
                );
            end if;

            if run("Writes targeting x0 do not trigger register file short circuit") then
                instr_mem_array <= (
                    "00000000011100000000000000010011",  -- ADDI x0, x0, 7
                    "00000000000100000000000110010011",  -- ADDI x3, x0, 1
                    "00000000001000000000001000010011",  -- ADDI x4, x0, 2
                    "00000000000100000000000100010011",  -- ADDI x2, x0, 1
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait for CLOCK_PERIOD * 9;

                check_equal(
                    unsigned(reg_file_spy(2)),
                    1,
                    "x0 write was incorrectly bypassed by the register file short circuit"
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

            --tests for sub
            if run("SUB works correctly with positive and negative results") then
                instr_mem_array <= (
                    "00000001010000000000000010010011",  -- ADDI x1, x0, 20
                    "00000000100000000000000100010011",  -- ADDI x2, x0, 8
                    "00000000000000000000000000010011",  -- NOP
                    "00000000000000000000000000010011",  -- NOP
                    "00000000000000000000000000010011",  -- NOP
                    "00000000000000000000000000010011",  -- NOP
                    "01000000001000001000000110110011",  -- SUB x3, x1, x2
                    "01000000000100010000001000110011",  -- SUB x4, x2, x1
                    others => "00000000000000000000000000010011"
                );
                wait for 1 ps;
                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);
                rst <= '0';
                wait for CLOCK_PERIOD * 14;

                check_equal( unsigned(reg_file_spy(3)), 12, "Register mismatch for x3 (SUB positive result)");
                check_equal(signed(reg_file_spy(4)),-12,"Register mismatch for x4 (SUB negative/underflow result)");
            end if;
 
            if run("SUB is not misidentified from an ADDI immediate resembling its funct7") then
                instr_mem_array <= (
                    "00000110010000000000001010010011",  -- ADDI x5, x0, 100
                    "00000000000000000000000000010011",  -- NOP
                    "00000000000000000000000000010011",  -- NOP
                    "00000000000000000000000000010011",  -- NOP
                    "00000000000000000000000000010011",  -- NOP
                    "01000000000000101000000010010011",  -- ADDI x1, x5, 1024
                    others => "00000000000000000000000000010011"
                );
 
                wait for 1 ps;
                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);
                rst <= '0';
                wait for CLOCK_PERIOD * 12;
                check_equal(
                    unsigned(reg_file_spy(1)),
                    1124,
                    "Register mismatch for x1 (should be 100+1024=1124, not misread as a subtraction)"
                );
            end if;
 
            if run("ADDI sign extension boundary values") then
                instr_mem_array <= (
                    "01111111111100000000000010010011",  -- ADDI x1, x0, 2047
                    "10000000000000000000000100010011",  -- ADDI x2, x0, -2048
                    "00000000000000000000000110010011",  -- ADDI x3, x0, 0
                    "11111111111100000000001000010011",  -- ADDI x4, x0, -1
                    "00000000000100000000001010010011",  -- ADDI x5, x0, 1
                    others => "00000000000000000000000000010011"
                );
 
                wait for 1 ps;
 
                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);
 
                rst <= '0';
 
                wait for CLOCK_PERIOD * 14;
                check_equal(signed(reg_file_spy(1)), 2047,"Register mismatch for x1 (max positive 12-bit immediate)");
                check_equal(signed(reg_file_spy(2)), -2048, "Register mismatch for x2 (max negative/min 12-bit immediate)");
                check_equal(signed(reg_file_spy(3)), 0,"Register mismatch for x3 (zero immediate)");
                check_equal(signed(reg_file_spy(4)),-1, "Register mismatch for x4 (all-ones immediate)");
                check_equal(signed(reg_file_spy(5)),1,  "Register mismatch for x5 (positive one)");
            end if;
 
            if run("R-type register-register instructions beyond ADD") then
                instr_mem_array <= (
                    "00000000010100000000000010010011",  -- ADDI x1, x0, 5
                    "00000000001000000000000100010011",  -- ADDI x2, x0, 2
                    "11111111101100000000000110010011",  -- ADDI x3, x0, -5
                    "00000000000000000000000000010011",  -- NOP
                    "00000000000000000000000000010011",  -- NOP
                    "00000000000000000000000000010011",  -- NOP
                    "00000000000000000000000000010011",  -- NOP
                    "00000000001000001001001000110011",  -- SLL  x4, x1, x2
                    "00000000000100011010001010110011",  -- SLT  x5, x3, x1
                    "00000000000100011011001100110011",  -- SLTU x6, x3, x1
                    "00000000001000001100001110110011",  -- XOR  x7, x1, x2
                    "00000000001000011101010000110011",  -- SRL  x8, x3, x2
                    "01000000001000011101010010110011",  -- SRA  x9, x3, x2
                    "00000000001100001110010100110011",  -- OR   x10, x1, x3
                    "00000000001100001111010110110011",  -- AND  x11, x1, x3
                    others => "00000000000000000000000000010011"
                );
 
                wait for 1 ps;
 
                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);
 
                rst <= '0';
 
                wait for CLOCK_PERIOD * 22;
                check_equal(unsigned(reg_file_spy(4)), 20, "Register mismatch for x4 (SLL 5<<2)");
                check_equal(unsigned(reg_file_spy(5)), 1, "Register mismatch for x5 (SLT signed, -5<5)");
                check_equal(unsigned(reg_file_spy(6)), 0, "Register mismatch for x6 (SLTU unsigned, huge<5)");
                check_equal(unsigned(reg_file_spy(7)), 7, "Register mismatch for x7 (XOR 5^2)");
                check_equal(unsigned(reg_file_spy(8)), 1073741822, "Register mismatch for x8 (SRL logical, -5>>2)");
                check_equal(signed(reg_file_spy(9)), -2, "Register mismatch for x9 (SRA arithmetic, -5>>2)");
                check_equal(signed(reg_file_spy(10)), -1, "Register mismatch for x10 (OR 5 | -5)");
                check_equal(unsigned(reg_file_spy(11)), 1, "Register mismatch for x11 (AND 5 & -5)");
            end if;
 
            if run("Shift instructions handle boundary shift amounts") then
                instr_mem_array <= (
                    "00000000000100000000000010010011",  -- ADDI x1, x0, 1
                    "00000000000000000000000000010011",  -- NOP
                    "00000000000000000000000000010011",  -- NOP
                    "00000000000000000000000000010011",  -- NOP
                    "00000000000000000000000000010011",  -- NOP
                    "00000000000000001001000100010011",  -- SLLI x2, x1, 0
                    "00000001111100001001000110010011",  -- SLLI x3, x1, 31
                    "00000000000000001101001000010011",  -- SRLI x4, x1, 0
                    others => "00000000000000000000000000010011"
                );
 
                wait for 1 ps;
 
                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);
 
                rst <= '0';
 
                wait for CLOCK_PERIOD * 14;
 
                check_equal(unsigned(reg_file_spy(2)), 1, "Register mismatch for x2 (1 SLL 0, should be unchanged)");
                check_equal(signed(reg_file_spy(3)), -2147483648, "Register mismatch for x3 (1 SLL 31)");
                check_equal(unsigned(reg_file_spy(4)), 1, "Register mismatch for x4 (1 SRL 0, should be unchanged)");
            end if;
 
            if run("NOP does not modify architectural state") then
                instr_mem_array <= (
                    "00000000000000000000000000010011",  -- NOP
                    "00000000000000000000000000010011",  -- NOP
                    "00000000000000000000000000010011",  -- NOP
                    "00000000000000000000000000010011",  -- NOP
                    "00000000000000000000000000010011",  -- NOP
                    "00000000000000000000000000010011",  -- NOP
                    "00000000010100000000000010010011",  -- ADDI x1, x0, 5 (after the NOPs)
                    others => "00000000000000000000000000010011"
                );
 
                wait for 1 ps;
 
                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);
 
                rst <= '0';
 
                wait for CLOCK_PERIOD * 14;
 
                check_equal(unsigned(reg_file_spy(1)), 5, "Register mismatch for x1 (instruction after a run of NOPs should still execute correctly)");
                check_equal(unsigned(reg_file_spy(2)), 0, "Register mismatch for x2 (never written -- confirms NOPs wrote nothing)");
            end if;

            if run("BNE works and does not have control hazards") then
                instr_mem_array <= (
                    "00000000010100000000000010010011",  -- $x1 <-  5
                    "00000000000100000001010001100011", -- if $x1 != $x0; then pc <- pc + 4; else nop; end
                    "00000000000100001000000100110011", -- $x2 <- $x1 + $x1 (should be skipped, causes a hazard)
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait until (?? << signal .introductory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_en) and << signal .introductory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_addr = 0 for CLOCK_PERIOD * 10;
                wait until falling_edge(clk);

                check_equal(
                    unsigned(reg_file_spy(1)),
                    5,
                    "Register mismatch for x1 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(2)),
                    0,
                    "Register mismatch for x2 (branch not taken or hazard)"
                );
            end if;

            if run("Branch-based loop works") then
                -- Calculate the 5th fibonnaci number. This tests BLT for looping,
                -- and whether both data and control hazards are being appropriately
                -- resolved: The former due to $x3, the loop variable, being decremented
                -- the instruction before the branch, and the latter by the test exit
                -- mechanism, which will prematurely trigger if the control hazard isn't
                -- being dealt with.
                instr_mem_array <= (
                    "00000000000100000000000010010011",  -- $x1 <-  1
                    "00000000000000000000000100010011",  -- $x2 <-  0
                    "00000000010100000000000110010011",  -- $x3 <-  5
                    "00000000000000001000001000010011",  -- $x4 <- $x1
                    "00000000000100010000000010110011",  -- $x1 <- $x1 + $x2
                    "00000000000000100000000100110011",  -- $x2 <- $x4
                    "11111111111100011000000110010011",  -- $x3 <- $x3 + (-1)
                    "11111110001100000010100011100011",  -- if 0 < $x3; then pc <- pc - 16; else nop; end
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                -- The loop here is fairly long, plus we're treating the no-op add after the branch as a
                -- control hazard, hence we also need to check the validity flag.
                wait until (?? << signal .introductory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_en) and (?? << signal .introductory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.valid) and << signal .introductory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_addr = 0 for CLOCK_PERIOD * 48;
                wait until falling_edge(clk);

                check_equal(
                    unsigned(reg_file_spy(3)),
                    0,
                    "Register mismatch for x3 (loop not finished)"
                );

                check_equal(
                    unsigned(reg_file_spy(1)),
                    8,
                    "Register mismatch for x1 (incorrect result)"
                );

                check_equal(
                    unsigned(reg_file_spy(2)),
                    5,
                    "Register mismatch for x2 (incorrect result)"
                );
            end if;

            if run("JAL works and writes to register") then
                -- This is the same test as branch, albeit unconditionally and writing
                -- a destination register.
                instr_mem_array <= (
                    "00000000010100000000000010010011",  -- $x1 <-  5
                    "00000000100000000000000111101111", -- $pc <- $pc + 8; $x3 <- $pc + 4
                    "00000000000100001000000100110011", -- $x2 <- $x1 + $x1 (should be skipped, causes a hazard)
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait until (?? << signal .introductory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_en) and << signal .introductory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_addr = 0 for CLOCK_PERIOD * 10;
                wait until falling_edge(clk);

                check_equal(
                    unsigned(reg_file_spy(1)),
                    5,
                    "Register mismatch for x1 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(2)),
                    0,
                    "Register mismatch for x2 (jump not taken or hazard)"
                );

                check_equal(
                    unsigned(reg_file_spy(3)),
                    RESET_VECTOR + 8,
                    "Register mismatch for x3 (jump did not write to register or wrote bad value)"
                );
            end if;

            if run("JALR works and writes to register") then
                -- Same as BNE and JAL, but with the offset partially loaded into a register,
                -- and the other half loaded from the immediate. Since we don't want to rely
                -- on AUIPC being implemented, we'll do this by using a JR to jump forward by
                -- a single instruction, then use the offset from there.
                instr_mem_array <= (
                    "00000000010100000000000010010011",  -- $x1 <-  5
                    "00000000001000000000000100010011",  -- $x2 <-  2
                    "00000000010000000000000111101111", -- $pc <- $pc + 8; $x3 <- $pc + 4
                    "00000000010000011000000111100111", -- $pc <- $pc + $x3 + 4; $x3 <- $pc + 4
                    "00000000000100001000000100110011", -- $x2 <- $x1 + $x1 (should be skipped, causes a hazard)
                    "00000000000100001000001000110011", -- $x4 <- $x1 + $x1 (should not be skipped)
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait until (?? << signal .introductory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_en) and << signal .introductory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_addr = 0 for CLOCK_PERIOD * 16;
                wait until falling_edge(clk);

                check_equal(
                    unsigned(reg_file_spy(1)),
                    5,
                    "Register mismatch for x1 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(2)),
                    2,
                    "Register mismatch for x2 (jump not taken or hazard)"
                );

                check_equal(
                    unsigned(reg_file_spy(3)),
                    RESET_VECTOR + 16,
                    "Register mismatch for x3 (jump did not write to register or wrote bad value)"
                );

                check_equal(
                    unsigned(reg_file_spy(4)),
                    10,
                    "Register mismatch for x4 (jump target too far forward)"
                );
            end if;
        end loop;

        test_runner_cleanup(runner);
    end process;
end architecture;