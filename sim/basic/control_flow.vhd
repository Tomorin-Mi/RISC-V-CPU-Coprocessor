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
                    "11111110101000000010100011100011",  -- if 0 < $x10; then pc <- pc - 16; else nop; end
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
        end loop;

        test_runner_cleanup(runner);
    end process;
end architecture;