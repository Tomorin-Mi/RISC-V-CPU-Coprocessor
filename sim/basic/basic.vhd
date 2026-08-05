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
            instr_mem_valid : in std_logic;
            data_mem_addr : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            data_mem_data : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            data_mem_valid : in std_logic;
            data_mem_write_en : out std_logic;
            data_mem_write_data : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            data_mem_write_width : out natural range 1 to 4;
            sw : in std_logic_vector (15 downto 0);
            led : out std_logic_vector (15 downto 0);
            display_register : out std_logic_vector (15 downto 0);
            uart_rx : in std_logic;
            uart_tx : out std_logic
        );
    end component;

    signal clk : std_logic := '0';
    constant CLOCK_PERIOD : time := 10 ns;
    signal rst : std_logic := '1';

    signal imem_addr : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal imem_data : std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0);
    signal imem_valid : std_logic;

    signal dmem_addr : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal dmem_data : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal dmem_valid : std_logic;
    signal dmem_write_en : std_logic;
    signal dmem_write_data : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal dmem_write_width : natural range 1 to 4;

    signal sw : std_logic_vector (15 downto 0);
    signal led : std_logic_vector (15 downto 0);
    signal display_register : std_logic_vector (15 downto 0);

    -- Units of instructions
    constant INSTR_MEMORY_SIZE : natural := 64;
    -- Units of bytes
    constant DATA_MEMORY_SIZE : natural := 256;

    type imem_array_t is array (0 to INSTR_MEMORY_SIZE - 1) of std_logic_vector(31 downto 0);
    type dmem_array_t is array (0 to DATA_MEMORY_SIZE - 1) of std_logic_vector(7 downto 0);
    signal instr_mem_array : imem_array_t;
    signal data_mem_array  : dmem_array_t := (others => (others => '0'));

    signal reg_file_spy : regfile_arr_t;
begin
    clock_proc: process begin
        loop
            wait for CLOCK_PERIOD / 2;
            clk <= not clk;
        end loop;
    end process;

    imem_proc: process (imem_addr, instr_mem_array)
        variable valid : std_logic := '0';
        variable instruction_be : std_logic_vector(INSTRUCTION_WIDTH - 1 downto 0);
    begin
        valid := '1' when (0 <= unsigned(imem_addr(REGISTER_WIDTH - 2 downto 2)) and unsigned(imem_addr(REGISTER_WIDTH - 2 downto 2)) <= (INSTR_MEMORY_SIZE - 1)) else '0';
        -- imem_data <= emu_mem.get_memory((others => '0'));
        imem_valid <= valid;

        if ?? valid then
            instruction_be := instr_mem_array(to_integer(unsigned(imem_addr(REGISTER_WIDTH - 2 downto 2))));

            -- Swap endianess manually. We won't use the function to do this to avoid it simply testing that the endianess swapper is an involution
            -- as opposed to actually checking if the processor is reading LE correctly.
            imem_data(31 downto 24) <= instruction_be(7 downto 0);
            imem_data(23 downto 16) <= instruction_be(15 downto 8);
            imem_data(15 downto 8)  <= instruction_be(23 downto 16);
            imem_data(7 downto 0)   <= instruction_be(31 downto 24);
        else
            imem_data <= (others => '0');
        end if;
    end process;

    dmem_proc: process (clk, rst, dmem_addr, dmem_write_en, dmem_write_data)
        variable valid : boolean;
        variable aligned : boolean;
    begin
        valid := 0 <= unsigned(dmem_addr(REGISTER_WIDTH - 5 downto 0)) and unsigned(dmem_addr(REGISTER_WIDTH - 5 downto 0)) <= (DATA_MEMORY_SIZE - 1);
        
        -- Alignment check. Since we're taking that in as a natural number, we can helpfully
        -- just use it as a bit mask.
        aligned := (dmem_write_width = 1) or (dmem_write_width = 2 and dmem_addr(0) = '0') or (dmem_write_width = 4 and dmem_addr(1 downto 0) = "00");

        if rising_edge(clk) then
            if valid then
                dmem_data(31 downto 24) <= data_mem_array(to_integer(unsigned(dmem_addr(REGISTER_WIDTH - 5 downto 0)) + 0));
                dmem_data(23 downto 16) <= data_mem_array(to_integer(unsigned(dmem_addr(REGISTER_WIDTH - 5 downto 0)) + 1));
                dmem_data(15 downto 8) <= data_mem_array(to_integer(unsigned(dmem_addr(REGISTER_WIDTH - 5 downto 0)) + 2));
                dmem_data(7 downto 0) <= data_mem_array(to_integer(unsigned(dmem_addr(REGISTER_WIDTH - 5 downto 0)) + 3));
                dmem_valid <= '1';
            else
                dmem_data <= (others => '0');
                dmem_valid <= '0';
            end if;
        end if;

        if rst = '1' then
            data_mem_array <= (others => (others => '0'));
        elsif rising_edge(clk) and dmem_write_en = '1' and aligned then
            case dmem_write_width is
                when 4 =>
                    data_mem_array(to_integer(unsigned(dmem_addr(REGISTER_WIDTH - 5 downto 0)) + 0)) <= dmem_write_data(31 downto 24);
                    data_mem_array(to_integer(unsigned(dmem_addr(REGISTER_WIDTH - 5 downto 0)) + 1)) <= dmem_write_data(23 downto 16);
                    data_mem_array(to_integer(unsigned(dmem_addr(REGISTER_WIDTH - 5 downto 0)) + 2)) <= dmem_write_data(15 downto 8);
                    data_mem_array(to_integer(unsigned(dmem_addr(REGISTER_WIDTH - 5 downto 0)) + 3)) <= dmem_write_data(7 downto 0);
                when 2 =>
                    data_mem_array(to_integer(unsigned(dmem_addr(REGISTER_WIDTH - 5 downto 0)) + 0)) <= dmem_write_data(15 downto 8);
                    data_mem_array(to_integer(unsigned(dmem_addr(REGISTER_WIDTH - 5 downto 0)) + 1)) <= dmem_write_data(7 downto 0);
                when 1 =>
                    data_mem_array(to_integer(unsigned(dmem_addr(REGISTER_WIDTH - 5 downto 0)) + 0)) <= dmem_write_data(7 downto 0);
                when others =>
                    report "Emulated data memory encountered an invalid alignment value. This shouldn't be possible!" severity error;
            end case;
        end if;
    end process;

    uut: core port map (
        clk => clk,
        rst => rst,
        instr_mem_addr => imem_addr,
        instr_mem_data => imem_data,
        instr_mem_valid => imem_valid,
        data_mem_addr => dmem_addr,
        data_mem_data => dmem_data,
        data_mem_valid => dmem_valid,
        data_mem_write_data => dmem_write_data,
        data_mem_write_en => dmem_write_en,
        data_mem_write_width => dmem_write_width,
        sw => sw,
        led => led,
        display_register => display_register,
        uart_rx => '1',
        uart_tx => open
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
                    "11111110001100000100100011100011",  -- if 0 < $x3; then pc <- pc - 16; else nop; end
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

            if run("Load and store work as expected") then
                -- Some light (and hazardous) loads and stores. This tests
                -- if loading and storing works, and if the hazards created
                -- by doing so work as well. It does not use LUI or AUIPC for
                -- building memory addresses - it is assumed these are not yet
                -- implemented.
                instr_mem_array <= (
                    "00010010001100000000000010010011",  -- $x1 <- 0x123
                    "00000000110000001001000010010011",  -- $x1 <- $x1 << 12
                    "01000101011000001110000010010011",  -- $x1 <- $x1 | 0x456
                    "00000000100000001001000010010011",  -- $x1 <- $x1 << 8
                    "00000111100000001110000010010011",  -- $x1 <- $x1 | 0x78
                    "11111111101100000000000100010011",  -- $x2 <- -5
                    "00000000111100000000000110010011",  -- $x3 <- 0xF
                    "00000001110000011001000110010011",  -- $x3 <- $x3 << 28
                    "00000000000100011010000000100011", -- M[$x3 + 0] <- $x1
                    "00000000000100011001001000100011", -- M[$x3 + 4] <- $x1[15:0]
                    "00000000000100011000010000100011", -- M[$x3 + 8] <- $x1[7:0]
                    "00000000001000011010011000100011", -- M[$x3 + 12] <- $x2
                    "00000000001000011001100000100011", -- M[$x3 + 16] <- $x2[15:0]
                    "00000000001000011000101000100011", -- M[$x3 + 20] <- $x2[7:0]
                    "00000000000000011010001000000011", -- $x4 <- M[$x3 + 3 : $x3 + 0]
                    "00000000010000011001001010000011", -- $x5 <- M[$x3 + 5 : $x3 + 4]
                    "00000000100000011000001100000011", -- $x6 <- M[$x3 + 8 : $x3 + 8]
                    "00000000010000011101001110000011", -- $x7 <- M[$x3 + 5 : $x3 + 4] (unsigned)
                    "00000000100000011100010000000011", -- $x8 <- M[$x3 + 8 : $x3 + 8] (unsigned)
                    "00000000110000011010010010000011", -- $x9 <- M[$x3 + 3 : $x3 + 12]
                    "00000001000000011001010100000011", -- $x10 <- M[$x3 + 5 : $x3 + 16]
                    "00000001010000011000010110000011", -- $x11 <- M[$x3 + 8 : $x3 + 20]
                    "00000001000000011101011000000011", -- $x12 <- M[$x3 + 5 : $x3 + 16] (unsigned)
                    "00000001010000011100011010000011", -- $x13 <- M[$x3 + 8 : $x3 + 20] (unsigned)
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait until (?? << signal .introductory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_en) and << signal .introductory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_addr = 0 for CLOCK_PERIOD * 64;

                wait until falling_edge(clk);

                -- The syntax for hexadecimal integer literals in VHDL is amusingly terrible.
                check_equal(
                    unsigned(reg_file_spy(1)),
                    16#1234_5678#,
                    "Register mismatch for x1 (setup)"
                );

                check_equal(
                    signed(reg_file_spy(2)),
                    -5,
                    "Register mismatch for x2 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(3)),
                    unsigned'(X"F0000000"),
                    "Register mismatch for x3 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(4)),
                    unsigned'(X"12345678"),
                    "Register mismatch for x4 (store/load word)"
                );

                check_equal(
                    unsigned(reg_file_spy(5)),
                    unsigned'(X"00005678"),
                    "Register mismatch for x5 (store/load half-word)"
                );

                check_equal(
                    unsigned(reg_file_spy(6)),
                    unsigned'(X"00000078"),
                    "Register mismatch for x6 (store/load byte)"
                );

                check_equal(
                    unsigned(reg_file_spy(7)),
                    unsigned'(X"00005678"),
                    "Register mismatch for x7 (store/load half-word, zero-extended)"
                );

                check_equal(
                    unsigned(reg_file_spy(8)),
                    unsigned'(X"00000078"),
                    "Register mismatch for x8 (store/load byte, zero-extended)"
                );

                check_equal(
                    signed(reg_file_spy(9)),
                    -5,
                    "Register mismatch for x9 (store/load word, negative value)"
                );

                check_equal(
                    signed(reg_file_spy(10)),
                    -5,
                    "Register mismatch for x10 (store/load half-word, negative value)"
                );

                check_equal(
                    signed(reg_file_spy(11)),
                    -5,
                    "Register mismatch for x11 (store/load byte, negative value)"
                );

                check_equal(
                    unsigned(reg_file_spy(12)),
                    unsigned'(X"0000FFFB"),
                    "Register mismatch for x12 (store/load half-word, negative value, zero-extended)"
                );

                check_equal(
                    unsigned(reg_file_spy(13)),
                    unsigned'(X"000000FB"),
                    "Register mismatch for x13 (store/load byte, negative value, zero-extended)"
                );
            end if;

            if run("Memory is correctly little-endian") then
                -- Check that memory is LE. Technically RISC-V does not
                -- define an endianess, but all C compilers assume that
                -- it is LE, and don't work for some edge cases if
                -- configured for BE.
                instr_mem_array <= (
                    "00010010001100000000000010010011", -- $x1 <- 0x123
                    "00000000110000001001000010010011", -- $x1 <- $x1 << 12
                    "01000101011000001110000010010011", -- $x1 <- $x1 | 0x456
                    "00000000100000001001000010010011", -- $x1 <- $x1 << 8
                    "00000111100000001110000010010011", -- $x1 <- $x1 | 0x78
                    "00000000111100000000000100010011", -- $x2 <- 0xF
                    "00000001110000010001000100010011", -- $x2 <- $x2 << 28
                    "00000000000100010010000000100011", -- M[$x2 + 0] <- $x1
                    "00000000000100010001001000100011", -- M[$x2 + 4] <- $x1[15:0]
                    "00000000000000010000000110000011", -- $x3 <- M[$x2]
                    "00000000010000010000001000000011", -- $x4 <- M[$x2 + 4]
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait until (?? << signal .introductory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_en) and << signal .introductory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_addr = 0 for CLOCK_PERIOD * 32;
                wait until falling_edge(clk);

                -- The syntax for hexadecimal integer literals in VHDL is amusingly terrible.
                check_equal(
                    unsigned(reg_file_spy(1)),
                    16#1234_5678#,
                    "Register mismatch for x1 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(2)),
                    unsigned'(X"F0000000"),
                    "Register mismatch for x2 (setup)"
                );

                check_false(
                    unsigned(reg_file_spy(3)) = X"00000012",
                    "Register mismatch for x3. System is big-endian."
                );

                check_equal(
                    unsigned(reg_file_spy(3)),
                    unsigned'(X"00000078"),
                    "Register mismatch for x3 (unexpected value)"
                );

                check_false(
                    unsigned(reg_file_spy(4)) = X"00000056",
                    "Register mismatch for x4. System is big-endian."
                );

                check_equal(
                    unsigned(reg_file_spy(4)),
                    unsigned'(X"00000078"),
                    "Register mismatch for x4 (unexpected value)"
                );
            end if;

            if run("LUI and AUIPC work as expected") then
                -- There's not that much to these two. They're essentially immediates,
                -- but with no hazards since neither of them read from registers.
                instr_mem_array <= (
                    "00000000000000000001000010110111",  -- $x1 <- 0x1 << 12
                    "11111111111111111111000100110111",  -- $x2 <- 0xFFFFF << 12
                    "00000000000000000001000110010111",  -- $x3 <- pc + (0x1 << 12)
                    "11111111111111111111001000010111",  -- $x4 <- pc + (0xFFFFF << 12)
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
                    4096,
                    "Register mismatch for x1 (LUI, 1)"
                );

                check_equal(
                    unsigned(reg_file_spy(2)),
                    unsigned'(X"FFFFF000"),
                    "Register mismatch for x2 (LUI, max)"
                );

                check_equal(
                    unsigned(reg_file_spy(3)),
                    RESET_VECTOR + 8 + 4096,
                    "Register mismatch for x3 (AUIPC, 1)"
                );

                check_equal(
                    unsigned(reg_file_spy(4)),
                    unsigned(RESET_VECTOR) + 12 + unsigned'(X"FFFFF000"),
                    "Register mismatch for x4 (AUIPC, max)"
                );
            end if;
        end loop;

        test_runner_cleanup(runner);
    end process;
end architecture;