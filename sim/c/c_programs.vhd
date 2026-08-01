-- Compiled or assembled code test bench.
--    - Written by z5488646 for the UNSW COMP3211 Design Project, 26T2.
--
-- This testbench runs programs derived from an actual assembler and/or C compiler,
-- serving as a much more exhaustive test of the processor's functionality. Unlike
-- the other test benches, which are hand-written machine code, these all use compiled
-- or assembled code via GCC and GAS.
--
-- Predictably, this makes the most assumptions of any of the test benches: It expects
-- the full RV32I base integer instruction set to be correctly implemented and free of
-- hazards.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;
use work.c_test_ref.all;

library vunit_lib;
context vunit_lib.vunit_context;

entity c_program_tb is
    generic (runner_cfg : string);
end entity;

architecture tb of c_program_tb is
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
            data_mem_write_width : out natural range 1 to 4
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

    -- Units of bytes
    constant INSTR_MEMORY_SIZE : natural := 4096;
    -- Units of bytes
    constant DATA_MEMORY_SIZE : natural := 196608;

    type imem_array_t is array (0 to INSTR_MEMORY_SIZE - 1) of std_logic_vector(7 downto 0);
    type dmem_array_t is array (0 to DATA_MEMORY_SIZE - 1) of std_logic_vector(7 downto 0);
    signal instr_mem_array : imem_array_t;
    signal data_mem_array  : dmem_array_t := (others => (others => '0'));
    signal data_mem_array_reset  : dmem_array_t;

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
        variable base_idx : integer;
    begin
        valid := '1' when (0 <= unsigned(imem_addr(REGISTER_WIDTH - 2 downto 0)) and unsigned(imem_addr(REGISTER_WIDTH - 2 downto 0)) <= INSTR_MEMORY_SIZE) else '0';
        imem_valid <= valid;

        if ?? valid then
            -- Since we read IMEM in as big endian, we'll swap that here.
            -- TODO fetch needs to perform an endianess swap!
            base_idx := to_integer(unsigned(imem_addr(REGISTER_WIDTH - 2 downto 0)));
            imem_data(7 downto 0) <= instr_mem_array(base_idx);
            imem_data(15 downto 8) <= instr_mem_array(base_idx + 1);
            imem_data(23 downto 16) <= instr_mem_array(base_idx + 2);
            imem_data(31 downto 24) <= instr_mem_array(base_idx + 3);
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

        if rst = '1' then
            data_mem_array <= data_mem_array_reset;
        elsif rising_edge(clk) and dmem_write_en = '1' then
            if aligned then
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
            else
                assert false report "Misaligned write! Offending address: " & to_hstring(unsigned(dmem_addr)) severity warning;
            end if;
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
        data_mem_write_width => dmem_write_width
    );

    -- We will continue to use this for introspection. Later tests should not do this.
    reg_file_spy <= << signal .c_program_tb.uut.register_file_inst.regfile_arr : regfile_arr_t >>;

    test_main: process begin
        test_runner_setup(runner, runner_cfg);

        while test_suite loop
            if run("Assembly fibonnaci calculation works as expected") then
                for i in 0 to FIB_AS_TEST_IMEM_INIT'length - 1 loop
                    instr_mem_array(i) <= FIB_AS_TEST_IMEM_INIT(i);
                end loop;
                instr_mem_array(FIB_AS_TEST_IMEM_INIT'length - 1 to instr_mem_array'length - 1) <= (others => (others => '0'));

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait until (<< signal .c_program_tb.uut.take_branch : boolean >>) and (unsigned(<< signal .c_program_tb.uut.branch_vector : std_logic_vector(REGISTER_WIDTH - 1 downto 0) >>) = 0) for CLOCK_PERIOD * 384;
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

            if run("C fibonnaci calculation works as expected") then
                for i in 0 to FIB_C_TEST_IMEM_INIT'length - 1 loop
                    instr_mem_array(i) <= FIB_C_TEST_IMEM_INIT(i);
                end loop;
                instr_mem_array(FIB_C_TEST_IMEM_INIT'length - 1 to instr_mem_array'length - 1) <= (others => (others => '0'));

                for i in 0 to FIB_C_TEST_DMEM_INIT'length - 1 loop
                    data_mem_array_reset(i) <= FIB_C_TEST_DMEM_INIT(i);
                end loop;
                data_mem_array_reset(FIB_C_TEST_DMEM_INIT'length - 1 to data_mem_array_reset'length - 1) <= (others => (others => '0'));

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait until (<< signal .c_program_tb.uut.take_branch : boolean >>) and (unsigned(<< signal .c_program_tb.uut.branch_vector : std_logic_vector(REGISTER_WIDTH - 1 downto 0) >>) = 0) for CLOCK_PERIOD * 1024;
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