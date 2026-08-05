-- Control flow tests.
--  - Written by z5488646 for the UNSW COMP3211 Design Project, 2026 T2.
--
-- This testbench contains more complex control flow tests, namely those simulating function calls
-- using JAL that also contain branch-based loops, and those that contain load hazards requiring
-- branch evaluation stalls.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.numeric_std_unsigned.all;

use work.riscv.all;
use work.implementation.all;

library vunit_lib;
context vunit_lib.vunit_context;

entity control_flow_tb is
    generic (runner_cfg : string);
end entity;

architecture tb of control_flow_tb is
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
        valid := '1' when (0 <= unsigned(imem_addr(REGISTER_WIDTH - 2 downto 2)) and unsigned(imem_addr(REGISTER_WIDTH - 2 downto 2)) <= 63) else '0';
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

    -- We will continue to use this for introspection. Later tests should not do this.
    reg_file_spy <= << signal .control_flow_tb.uut.register_file_inst.regfile_arr : regfile_arr_t >>;

    test_main: process begin
        test_runner_setup(runner, runner_cfg);

        while test_suite loop
            if run("JAL-based function calls containing loops work as expected") then
                -- Uses our fibonnaci function from the basic test bench, but this time, 
                -- calls it as a function several times using JAL and JALR, thus testing
                -- all three control flow instructions with several hazards present,
                -- along with several data hazards for our ALU instructions.
                instr_mem_array <= (
                    "00000010100000000000000001101111", -- jr $0, 40
                    "00000000000100000000001010010011",    -- $x5 <-  1
                    "00000000000000000000001100010011",    -- $x6 <-  0
                    "00000000000000101000001110010011",   -- $x7 <- $x5
                    "00000000011000101000001010110011",   -- $x5 <- $x5 + $x6
                    "00000000000000111000001100010011",   -- $x6 <- $x7
                    "11111111111101010000010100010011",    -- $x10 <- $x10 + (-1)
                    "11111110101000000100100011100011",  -- if 0 != $x10; then pc <- pc - 16; else nop; end
                    "00000000000000101000010100110011",   -- $x10 <- $x5
                    "00000000000000001000000001100111",   -- jr $ra (x1)
                    "00000000010100000000010100010011",    -- $x10 <-  5
                    "11111101100111111111000011101111",   -- jal $ra -40, our function call.
                    "00000000000001010000100100010011",   -- $x18 <- $x10
                    "00000000101000000000010100010011",    -- $x10 <-  10
                    "11111100110111111111000011101111",   -- jal $ra -52
                    "00000000000001010000100110010011",   -- $x19 <- $x10
                    "00000010000000000000010100010011",    -- $x10 <-  32
                    "11111100000111111111000011101111",   -- jal $ra -64
                    "00000000000001010000101000010011",   -- $x20 <- $x10
                    "00000000000000000000000001100011", -- BEQ $0, $0, 0 (an infinite loop)
                    others => "00000000000000000000000000000000" -- Invalid instructions. Since we're stalling by an infinite loop, the test will fail if any of these make it to decode (i.e., due to a bad calculation of the branch vector).
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait until (<< signal .control_flow_tb.uut.take_branch : boolean >>) and (unsigned(<< signal .control_flow_tb.uut.branch_vector : std_logic_vector(REGISTER_WIDTH - 1 downto 0) >>) = 0) for CLOCK_PERIOD * 384;
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                -- Check our results.
                check_equal(
                    unsigned(reg_file_spy(18)),
                    8,
                    "Register mismatch for x18 (incorrect result)"
                );

                check_equal(
                    unsigned(reg_file_spy(19)),
                    89,
                    "Register mismatch for x19 (incorrect result)"
                );

                check_equal(
                    unsigned(reg_file_spy(20)),
                    3524578,
                    "Register mismatch for x20 (incorrect result)"
                );
            end if;

            if run("Branches and jumps immediately subsequent to loads work as expected") then
                -- This test has two cases: The case where memory is being used as one of the
                -- comparison operands in a branch instruction, and the case where the offset
                -- of a JALR is coming from memory. Like all tests in this test bench, this
                -- assumes the basic test bench is passing such that a branch to itself can be
                -- used to infinitely loop at the end of a test to signal its completion.

                -- Case 1: Branch comparison

                -- Initialize some value into x3, store a different one from x1, then perform
                -- a load into x3 and branch based on it. If the branch is not taken, then the
                -- hazard was not resolved. If the branch is taken, then this hazard is not
                -- present. Do the same with a JALR with different registers.
                instr_mem_array <= (
                    "00000000100000000000000010010011", -- $x1 <- 0x8
                    "00000000111100000000000100010011", -- $x2 <- 0xF
                    "00000001110000010001000100010011", -- $x2 <- $x2 << 28
                    "00000000000100010000000000100011", -- M[$x2] <- $x1
                    "00000000000000010000000110000011", -- $x3 <- M[$x2]
                    "00000000001100000001010001100011", -- BNE $x3, $x0, 8
                    "00000000000100000000001000010011", -- $x4 <- 0x1 (should be skipped)
                    "10000000000000000000001010110111", -- $x5 <- 0x80000000
                    "00000011010000101000001010010011", -- $x5 <- $x5 + 0x34
                    "00000000010100010010000000100011", -- M[$x2] <- $x5
                    "00000000000000010010001100000011", -- $x6 <- M[$x2]
                    "00000000000000110000000001100111", -- JALR pc + $x6
                    "00000000000100000000001110010011", -- $x7 <- 0x1 (should be skipped)
                    "00000000000000000000000001100011", -- BEQ $x0, $x0, 0 (hcf)
                    others => "00000000000000000000000000000000"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                --wait until (<< signal .control_flow_tb.uut.take_branch : boolean >>) and (unsigned(<< signal .control_flow_tb.uut.branch_vector : std_logic_vector(REGISTER_WIDTH - 1 downto 0) >>) = 0) for CLOCK_PERIOD * 384;
                wait for CLOCK_PERIOD * 20;
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                check_equal(
                    unsigned(reg_file_spy(1)),
                    8,
                    "Register mismatch for x1 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(2)),
                    unsigned'(X"F0000000"),
                    "Register mismatch for x2 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(3)),
                    8,
                    "Register mismatch for x3 (branch, load)"
                );

                check_equal(
                    unsigned(reg_file_spy(4)),
                    0,
                    "Register mismatch for x4 (branch, hazard)"
                );

                check_equal(
                    unsigned(reg_file_spy(5)),
                    unsigned'(X"8000_0034"),
                    "Register mismatch for x5 (jump, setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(6)),
                    unsigned'(X"8000_0034"),
                    "Register mismatch for x6 (jump, load)"
                );

                check_equal(
                    unsigned(reg_file_spy(7)),
                    0,
                    "Register mismatch for x7 (jump, hazard)"
                );
            end if;
        end loop;

        test_runner_cleanup(runner);
    end process;
end architecture;