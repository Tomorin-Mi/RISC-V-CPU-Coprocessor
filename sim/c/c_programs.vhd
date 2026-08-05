-- Compiled or assembled code test bench.
--    - Written by z5488646, z5535409 for the UNSW COMP3211 Design Project, 26T2.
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
    signal coproc_dispatch_spy : std_logic;
    signal coproc_write_en_spy : std_logic;
    signal cycles_since_reset : natural := 0;
    signal coproc_dispatch_count : natural := 0;
    signal coproc_write_count : natural := 0;
begin
    clock_proc: process begin
        loop
            wait for CLOCK_PERIOD / 2;
            clk <= not clk;
        end loop;
    end process;

    counters: process (clk, rst) begin
        if rst = '1' then
            cycles_since_reset <= 0;
            coproc_dispatch_count <= 0;
            coproc_write_count <= 0;
        elsif rising_edge(clk) then
            cycles_since_reset <= cycles_since_reset + 1;
            if coproc_dispatch_spy = '1' then
                coproc_dispatch_count <= coproc_dispatch_count + 1;
            end if;
            if coproc_write_en_spy = '1' then
                coproc_write_count <= coproc_write_count + 1;
            end if;
        end if;
    end process;

    imem_proc: process (imem_addr, instr_mem_array, rst)
        variable valid : std_logic := '0';
        variable base_idx : integer;
    begin
        valid := '1' when unsigned(imem_addr(REGISTER_WIDTH - 2 downto 0)) <= INSTR_MEMORY_SIZE - 4 else '0';
        imem_valid <= valid;

        if imem_addr(31) /= '1' then
            assert (?? rst) report "imem addr out of range: " & to_string(imem_addr) severity error;
        end if;

        if ?? valid then
            base_idx := to_integer(unsigned(imem_addr(REGISTER_WIDTH - 2 downto 0)));

            imem_data(31 downto 24) <= instr_mem_array(base_idx);
            imem_data(23 downto 16) <= instr_mem_array(base_idx + 1);
            imem_data(15 downto 8)  <= instr_mem_array(base_idx + 2);
            imem_data(7 downto 0)   <= instr_mem_array(base_idx + 3);
        else
            imem_data <= (others => '0');
        end if;
    end process;

    -- Check the settled address at the sampling edge. A combinational check
    -- here used to flag harmless delta-cycle glitches while the IMEM arbiter
    -- changed owners between pipeline stages.
    imem_range_check: process (clk) begin
        if rising_edge(clk) then
            assert rst = '1' or imem_addr(31) = '1'
                report "imem addr out of range: " & to_string(imem_addr)
                severity error;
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
        clk_en => '1',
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
    reg_file_spy <= << signal .c_program_tb.uut.register_file_inst.regfile_arr : regfile_arr_t >>;
    coproc_dispatch_spy <= << signal .c_program_tb.uut.coproc_dispatch : std_logic >>;
    coproc_write_en_spy <= << signal .c_program_tb.uut.coproc_mem_write_en : std_logic >>;

    test_main: process
        procedure load_sensorbench(
            constant program : c_test_arr_t;
            constant switch_value : natural
        ) is
        begin
            for i in 0 to program'length - 1 loop
                instr_mem_array(i) <= program(i);
            end loop;
            instr_mem_array(program'length to instr_mem_array'length - 1) <=
                (others => (others => '0'));
            data_mem_array_reset <= (others => (others => '0'));
            sw <= std_logic_vector(to_unsigned(switch_value, sw'length));
            wait for 1 ps;
            rst <= '1';
            wait for CLOCK_PERIOD * 3;
            wait until falling_edge(clk);
            rst <= '0';
            wait until
                << signal .c_program_tb.uut.io_controller_inst.write_en : std_logic >> = '1' and
                << signal .c_program_tb.uut.io_controller_inst.addr : std_logic_vector (REGISTER_WIDTH - 1 downto 0) >> = IO_SEGOUT_HI
                for CLOCK_PERIOD * 200000;
            wait for CLOCK_PERIOD * 8;
            wait until falling_edge(clk);
        end procedure;

        procedure check_sensorbench(
            constant expected_alarm_count : natural;
            constant expected_sum : natural;
            constant expected_hash : std_logic_vector(31 downto 0);
            constant expected_sensitivity : natural
        ) is
        begin
            check_equal(unsigned(display_register(7 downto 0)), expected_alarm_count,
                "Incorrect SensorBench display low byte");
            check_equal(unsigned(display_register(15 downto 8)), 0,
                "Incorrect SensorBench display high byte");
            check_equal(unsigned(reg_file_spy(18)), expected_alarm_count,
                "Incorrect SensorBench alarm count in x18");
            check_equal(unsigned(reg_file_spy(19)), expected_sum,
                "Incorrect SensorBench risk sum in x19");
            check_equal(unsigned(reg_file_spy(20)), unsigned(expected_hash),
                "Incorrect SensorBench hash in x20");
            check_equal(unsigned(reg_file_spy(21)), 1,
                "SensorBench did not report PASS in x21");
            check_equal(unsigned(reg_file_spy(22)), expected_sensitivity,
                "Incorrect SensorBench sensitivity in x22");
        end procedure;
    begin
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

                wait until (<< signal .c_program_tb.uut.take_branch : boolean >>) and (unsigned(<< signal .c_program_tb.uut.branch_vector : std_logic_vector(REGISTER_WIDTH - 1 downto 0) >>) = 0) for CLOCK_PERIOD * 2048;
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

            if run("C code is able to read data from instruction memory") then
                for i in 0 to IMEM_READ_TEST_IMEM_INIT'length - 1 loop
                    instr_mem_array(i) <= IMEM_READ_TEST_IMEM_INIT(i);
                end loop;
                instr_mem_array(IMEM_READ_TEST_IMEM_INIT'length - 1 to instr_mem_array'length - 1) <= (others => (others => '0'));

                data_mem_array_reset <= (others => (others => '0'));

                rst <= '0';

                wait until (<< signal .c_program_tb.uut.take_branch : boolean >>) and (unsigned(<< signal .c_program_tb.uut.branch_vector : std_logic_vector(REGISTER_WIDTH - 1 downto 0) >>) = 0) for CLOCK_PERIOD * 1024;
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                -- Check our results. If this fails because of that address exception,
                -- this register will be zero.
                check_equal(
                    unsigned(reg_file_spy(18)),
                    41,
                    "Register mismatch for x18 (incorrect result)"
                );
            end if;

            if run("C code is able to read from and write to MMIO registers") then
                for i in 0 to MMIO_TEST_IMEM_INIT'length - 1 loop
                    instr_mem_array(i) <= MMIO_TEST_IMEM_INIT(i);
                end loop;
                instr_mem_array(MMIO_TEST_IMEM_INIT'length - 1 to instr_mem_array'length - 1) <= (others => (others => '0'));

                data_mem_array_reset <= (others => (others => '0'));

                -- SW[7:0] = 0x34, and SW[15:8] = 0x12. This should be read as 0x1234 by the CPU.
                -- If read as 0x3412, then the IO controller isn't handling endianess correctly,
                -- and there are a few other interesting failure cases to handle.
                sw <= X"1234";

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait until (<< signal .c_program_tb.uut.take_branch : boolean >>) and (unsigned(<< signal .c_program_tb.uut.branch_vector : std_logic_vector(REGISTER_WIDTH - 1 downto 0) >>) = 0) for CLOCK_PERIOD * 1024;
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                -- Check our results. For once, we're not checking just the register file!
                check_equal(
                    unsigned(reg_file_spy(18)),
                    unsigned'(X"1234"),
                    "Register mismatch for x18 (incorrect result)"
                );

                -- The C code on the other hand writes 0x1234 as a half word to the LEDs.
                -- This should write as 0x3412.
                check_equal(
                    unsigned(led),
                    unsigned'(X"3412"),
                    "LED mismatch"
                );
            end if;

            if run("No-coprocessor benchmark works as expected") then
                for i in 0 to BENCH_NO_COPROC_TEST_IMEM_INIT'length - 1 loop
                    instr_mem_array(i) <= BENCH_NO_COPROC_TEST_IMEM_INIT(i);
                end loop;

                instr_mem_array(BENCH_NO_COPROC_TEST_IMEM_INIT'length to instr_mem_array'length - 1) <= (others => (others => '0'));

                data_mem_array_reset <= (others => (others => '0'));

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                -- The final display write marks benchmark completion. We'll signal spy to catch this.
                wait until << signal .c_program_tb.uut.io_controller_inst.write_en : std_logic >> = '1' and << signal .c_program_tb.uut.io_controller_inst.addr : std_logic_vector (REGISTER_WIDTH - 1 downto 0) >> = IO_SEGOUT_HI for CLOCK_PERIOD * 200000;

                wait for CLOCK_PERIOD * 2;

                -- 99 retained records and average 71 (0x0047).
                check_equal(unsigned(data_mem_array(16#02BC#)), 99,
                            "Incorrect retained record count");

                check_equal(unsigned(data_mem_array(16#02BE#)), 16#47#,
                            "Incorrect benchmark average low byte");

                check_equal(unsigned(data_mem_array(16#02BF#)), 16#00#,
                            "Incorrect benchmark average high byte");

                check_equal(unsigned(display_register(7 downto 0)), 16#47#,
                            "Incorrect display low byte");

                check_equal(unsigned(display_register(15 downto 8)), 16#00#,
                            "Incorrect display high byte");

                -- Empty M5 for ID 0x8C becomes 0; total becomes 42.
                check_equal(unsigned(data_mem_array(16#0290#)), 0,
                            "Empty mark was not replaced with zero");

                check_equal(unsigned(data_mem_array(16#0291#)), 42,
                            "Incorrect total after replacing empty mark");

                -- ID 0x8D totals 108, so it must be capped at 100.
                check_equal(unsigned(data_mem_array(16#0298#)), 100,
                            "Total mark was not capped at 100");

                -- Duplicate ID 0x91: retain the record with total 86.
                check_equal(unsigned(data_mem_array(16#02A0#)), 16#91#,
                            "Incorrect retained duplicate ID");

                check_equal(unsigned(data_mem_array(16#02A6#)), 86,
                            "Did not retain the highest-scoring duplicate");

                -- The following record should immediately be ID 0x93.
                check_equal(unsigned(data_mem_array(16#02A7#)), 16#93#,
                            "Duplicate record was not removed");
            end if;

            if run("Sensor benchmark CPU-only works with synchronous DMEM") then
                load_sensorbench(SENSORBENCH_CPU_TEST_IMEM_INIT, 0);
                report "SensorBench CPU-only completion cycles: " &
                    to_string(cycles_since_reset);
                check_equal(coproc_dispatch_count, 0,
                    "CPU-only SensorBench unexpectedly dispatched the coprocessor");
                check_sensorbench(5, 1754, X"E783FFE0", 1);
            end if;

            if run("Sensor benchmark CPU and coprocessor works with synchronous DMEM") then
                load_sensorbench(SENSORBENCH_COPROC_TEST_IMEM_INIT, 0);
                report "SensorBench CPU+coprocessor x1 completion cycles: " &
                    to_string(cycles_since_reset);
                check_equal(coproc_dispatch_count, 3,
                    "SensorBench did not dispatch exactly three custom instructions");
                check_equal(coproc_write_count, 198,
                    "Unexpected number of coprocessor DMEM writes");
                check_equal(unsigned(data_mem_array(16#0FFF#)), 1,
                    "Coprocessor completion status was not set");
                check_sensorbench(5, 1754, X"E783FFE0", 1);

                load_sensorbench(SENSORBENCH_COPROC_TEST_IMEM_INIT, 1);
                report "SensorBench CPU+coprocessor x2 completion cycles: " &
                    to_string(cycles_since_reset);
                check_equal(coproc_dispatch_count, 3,
                    "SensorBench x2 dispatch count mismatch");
                check_equal(coproc_write_count, 198,
                    "SensorBench x2 write count mismatch");
                check_sensorbench(39, 3090, X"45B8D218", 2);

                load_sensorbench(SENSORBENCH_COPROC_TEST_IMEM_INIT, 2);
                report "SensorBench CPU+coprocessor x3 completion cycles: " &
                    to_string(cycles_since_reset);
                check_equal(coproc_dispatch_count, 3,
                    "SensorBench x3 dispatch count mismatch");
                check_equal(coproc_write_count, 198,
                    "SensorBench x3 write count mismatch");
                check_sensorbench(52, 3601, X"09ACC007", 3);
            end if;
        end loop;

        test_runner_cleanup(runner);
    end process;
end architecture;
