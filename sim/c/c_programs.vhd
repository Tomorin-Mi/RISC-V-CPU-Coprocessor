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
            coproc_mem_addr : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            coproc_mem_read_data : in std_logic_vector (7 downto 0);
            coproc_mem_write_en : out std_logic;
            coproc_mem_write_data : out std_logic_vector (7 downto 0)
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

    signal coproc_mem_addr : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal coproc_mem_read_data : std_logic_vector (7 downto 0);
    signal coproc_mem_write_en : std_logic;
    signal coproc_mem_write_data : std_logic_vector (7 downto 0);
    signal coproc_dispatch_spy : std_logic;
    signal cycles_since_reset : natural := 0;
    signal coproc_dispatch_count : natural := 0;
    signal coproc_write_count : natural := 0;

    -- Units of bytes
    constant INSTR_MEMORY_SIZE : natural := 4096;
    -- Units of bytes
    constant DATA_MEMORY_SIZE : natural := 196608;

    type imem_array_t is array (0 to INSTR_MEMORY_SIZE - 1) of std_logic_vector(7 downto 0);
    type dmem_array_t is array (0 to DATA_MEMORY_SIZE - 1) of std_logic_vector(7 downto 0);
    signal instr_mem_array : imem_array_t;
    signal data_mem_array  : dmem_array_t := (others => (others => '0'));
    signal data_mem_array_reset  : dmem_array_t := (others => (others => '0'));

    signal reg_file_spy : regfile_arr_t;
begin
    clock_proc: process begin
        loop
            wait for CLOCK_PERIOD / 2;
            clk <= not clk;
        end loop;
    end process;

    counters: process (clk, rst)
    begin
        if rst = '1' then
            cycles_since_reset <= 0;
            coproc_dispatch_count <= 0;
            coproc_write_count <= 0;
        elsif rising_edge(clk) then
            cycles_since_reset <= cycles_since_reset + 1;
            if coproc_dispatch_spy = '1' then
                coproc_dispatch_count <= coproc_dispatch_count + 1;
            end if;
            if coproc_mem_write_en = '1' then
                coproc_write_count <= coproc_write_count + 1;
            end if;
        end if;
    end process;

    imem_proc: process (imem_addr, instr_mem_array)
        variable valid : std_logic := '0';
        variable base_idx : integer;
    begin
        valid := '0';
        if not is_x(imem_addr) then
            valid := '1'
                when unsigned(imem_addr(REGISTER_WIDTH - 2 downto 0)) <=
                     INSTR_MEMORY_SIZE - 4
                else '0';
        end if;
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

    dmem_proc: process (all)
    variable dmem_ok, imem_ok, imem_region, aligned, coproc_ok : boolean;
    variable dmem_addr_known, coproc_addr_known : boolean;
    variable dmem_idx, imem_idx, coproc_idx : integer;
    begin
        dmem_idx := 0;
        imem_idx := 0;
        coproc_idx := 0;
        dmem_addr_known := not is_x(dmem_addr);
        coproc_addr_known := not is_x(coproc_mem_addr);

        if dmem_addr_known then
            dmem_idx := to_integer(
                unsigned(dmem_addr(REGISTER_WIDTH - 5 downto 0)));
            imem_idx := to_integer(
                unsigned(dmem_addr(REGISTER_WIDTH - 2 downto 0)));
        end if;

        if coproc_addr_known then
            coproc_idx := to_integer(
                unsigned(coproc_mem_addr(REGISTER_WIDTH - 5 downto 0)));
        end if;

        imem_region := dmem_addr_known and dmem_addr(31 downto 30) = "10";
        dmem_ok := dmem_addr_known and dmem_idx <= DATA_MEMORY_SIZE - 4;
        imem_ok := imem_region and imem_idx <= INSTR_MEMORY_SIZE - 4;
        coproc_ok := coproc_addr_known and
                     coproc_mem_addr(31 downto 28) = X"C" and
                     coproc_idx <= DATA_MEMORY_SIZE - 1;

        aligned :=
            dmem_write_width = 1 or
            (dmem_write_width = 2 and dmem_addr(0) = '0') or
            (dmem_write_width = 4 and dmem_addr(1 downto 0) = "00");

        if imem_ok then
            dmem_data(31 downto 24) <= instr_mem_array(imem_idx);
            dmem_data(23 downto 16) <= instr_mem_array(imem_idx + 1);
            dmem_data(15 downto 8)  <= instr_mem_array(imem_idx + 2);
            dmem_data(7 downto 0)   <= instr_mem_array(imem_idx + 3);
            dmem_valid <= '1';

        elsif dmem_ok then
            dmem_data(31 downto 24) <= data_mem_array(dmem_idx);
            dmem_data(23 downto 16) <= data_mem_array(dmem_idx + 1);
            dmem_data(15 downto 8)  <= data_mem_array(dmem_idx + 2);
            dmem_data(7 downto 0)   <= data_mem_array(dmem_idx + 3);
            dmem_valid <= '1';

        else
            dmem_data  <= (others => '0');
            dmem_valid <= '0';
        end if;

        if coproc_ok then
            coproc_mem_read_data <= data_mem_array(coproc_idx);
        else
            coproc_mem_read_data <= (others => '0');
        end if;

        if rst = '1' then
            data_mem_array <= data_mem_array_reset;

        elsif rising_edge(clk) then
            if dmem_write_en = '1' then
                if imem_region then
                    assert false report "Attempted write to program ROM" severity error;

                elsif not dmem_ok then
                    assert false report "Write outside simulated DMEM" severity error;

                elsif not aligned then
                    assert false
                        report "Misaligned write at " & to_hstring(unsigned(dmem_addr))
                        severity warning;

                else
                    case dmem_write_width is
                        when 4 =>
                            data_mem_array(dmem_idx)     <= dmem_write_data(31 downto 24);
                            data_mem_array(dmem_idx + 1) <= dmem_write_data(23 downto 16);
                            data_mem_array(dmem_idx + 2) <= dmem_write_data(15 downto 8);
                            data_mem_array(dmem_idx + 3) <= dmem_write_data(7 downto 0);

                        when 2 =>
                            data_mem_array(dmem_idx)     <= dmem_write_data(15 downto 8);
                            data_mem_array(dmem_idx + 1) <= dmem_write_data(7 downto 0);

                        when 1 =>
                            data_mem_array(dmem_idx) <= dmem_write_data(7 downto 0);

                        when others =>
                            report "Invalid memory write width" severity error;
                    end case;
                end if;
            end if;

            if coproc_mem_write_en = '1' then
                assert coproc_ok
                    report "Coprocessor write outside simulated DMEM"
                    severity failure;

                assert not (dmem_write_en = '1' and dmem_ok and
                    coproc_idx >= dmem_idx and
                    coproc_idx < dmem_idx + dmem_write_width)
                    report "CPU/coprocessor simulated DMEM write collision"
                    severity failure;

                if coproc_ok then
                    data_mem_array(coproc_idx) <= coproc_mem_write_data;
                end if;
            end if;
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
        coproc_mem_addr => coproc_mem_addr,
        coproc_mem_read_data => coproc_mem_read_data,
        coproc_mem_write_en => coproc_mem_write_en,
        coproc_mem_write_data => coproc_mem_write_data
    );

    -- We will continue to use this for introspection. Later tests should not do this.
    reg_file_spy <= << signal .c_program_tb.uut.register_file_inst.regfile_arr : regfile_arr_t >>;
    coproc_dispatch_spy <= << signal .c_program_tb.uut.coproc_dispatch : std_logic >>;

    test_main: process
        procedure run_coproc_sensorbench(switch_value : natural) is
        begin
            for i in 0 to SENSORBENCH_COPROC_TEST_IMEM_INIT'length - 1 loop
                instr_mem_array(i) <= SENSORBENCH_COPROC_TEST_IMEM_INIT(i);
            end loop;

            instr_mem_array(
                SENSORBENCH_COPROC_TEST_IMEM_INIT'length
                to instr_mem_array'length - 1
            ) <= (others => (others => '0'));

            data_mem_array_reset <= (
                16#4005# => std_logic_vector(to_unsigned(switch_value, 8)),
                others => (others => '0'));

            wait for 1 ps;
            rst <= '1';
            wait for CLOCK_PERIOD * 3;
            wait until falling_edge(clk);
            rst <= '0';

            wait until
                dmem_write_en = '1' and dmem_addr = IO_SEGOUT_HI
                for CLOCK_PERIOD * 200000;
        end procedure;

        procedure check_coproc_sensorbench(
            expected_alarm_count : natural;
            expected_sum : natural;
            expected_hash : std_logic_vector(31 downto 0);
            expected_sensitivity : natural
        ) is
        begin
            wait for CLOCK_PERIOD * 8;
            wait until falling_edge(clk);

            check_equal(coproc_dispatch_count, 3,
                "SensorBench did not dispatch exactly three custom instructions");
            check_equal(coproc_write_count, 198,
                "Unexpected number of coprocessor DMEM writes");
            check_equal(unsigned(data_mem_array(16#0FFF#)), 1,
                "Coprocessor completion status was not set");
            check_equal(unsigned(data_mem_array(16#4001#)), expected_alarm_count,
                "Incorrect coprocessor SensorBench display low byte");
            check_equal(unsigned(data_mem_array(16#4002#)), 0,
                "Incorrect coprocessor SensorBench display high byte");
            check_equal(unsigned(reg_file_spy(18)), expected_alarm_count,
                "Incorrect coprocessor SensorBench alarm count in x18");
            check_equal(unsigned(reg_file_spy(19)), expected_sum,
                "Incorrect coprocessor SensorBench risk sum in x19");
            check_equal(unsigned(reg_file_spy(20)), unsigned(expected_hash),
                "Incorrect coprocessor SensorBench hash in x20");
            check_equal(unsigned(reg_file_spy(21)), 1,
                "Coprocessor SensorBench did not report PASS in x21");
            check_equal(unsigned(reg_file_spy(22)), expected_sensitivity,
                "Incorrect coprocessor SensorBench sensitivity in x22");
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

                -- The final display write marks benchmark completion.
                wait until
                    dmem_write_en = '1' and dmem_addr = IO_SEGOUT_HI
                    for CLOCK_PERIOD * 200000;

                wait for CLOCK_PERIOD * 2;

                -- 99 retained records and average 71 (0x0047).
                check_equal(unsigned(data_mem_array(16#02BC#)), 99,
                            "Incorrect retained record count");

                check_equal(unsigned(data_mem_array(16#02BE#)), 16#47#,
                            "Incorrect benchmark average low byte");

                check_equal(unsigned(data_mem_array(16#02BF#)), 16#00#,
                            "Incorrect benchmark average high byte");

                check_equal(unsigned(data_mem_array(16#4001#)), 16#47#,
                            "Incorrect display low byte");

                check_equal(unsigned(data_mem_array(16#4002#)), 16#00#,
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

            if run("Sensor benchmark CPU-only works as expected") then
                -- Load SensorBench into instruction memory.
                for i in 0 to SENSORBENCH_CPU_TEST_IMEM_INIT'length - 1 loop
                    instr_mem_array(i) <=
                        SENSORBENCH_CPU_TEST_IMEM_INIT(i);
                end loop;

                instr_mem_array(
                    SENSORBENCH_CPU_TEST_IMEM_INIT'length
                    to instr_mem_array'length - 1
                ) <= (others => (others => '0'));

                -- Zeroed switches select sensitivity x1.
                data_mem_array_reset <= (others => (others => '0'));

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);
                rst <= '0';

                -- Writing the upper seven-segment byte marks completion.
                wait until
                    dmem_write_en = '1' and dmem_addr = IO_SEGOUT_HI
                    for CLOCK_PERIOD * 200000;

                report "SensorBench CPU-only completion cycles: " &
                       to_string(cycles_since_reset);

                wait for CLOCK_PERIOD * 8;
                wait until falling_edge(clk);

                -- Seven-segment output contains alarm_count = 5.
                check_equal(
                    unsigned(data_mem_array(16#4001#)),
                    5,
                    "Incorrect SensorBench display low byte"
                );

                check_equal(
                    unsigned(data_mem_array(16#4002#)),
                    0,
                    "Incorrect SensorBench display high byte"
                );

                -- Final benchmark results retained in saved registers.
                check_equal(
                    unsigned(reg_file_spy(18)),
                    5,
                    "Incorrect SensorBench alarm count in x18"
                );

                check_equal(
                    unsigned(reg_file_spy(19)),
                    1754,
                    "Incorrect SensorBench risk sum in x19"
                );

                check_equal(
                    unsigned(reg_file_spy(20)),
                    unsigned'(X"E783FFE0"),
                    "Incorrect SensorBench hash in x20"
                );

                check_equal(
                    unsigned(reg_file_spy(21)),
                    1,
                    "SensorBench did not report PASS in x21"
                );

                check_equal(
                    unsigned(reg_file_spy(22)),
                    1,
                    "Incorrect SensorBench sensitivity in x22"
                );

            elsif run("Sensor benchmark CPU and coprocessor works end-to-end") then
                run_coproc_sensorbench(0);
                report "SensorBench CPU+coprocessor x1 completion cycles: " &
                       to_string(cycles_since_reset);
                check_coproc_sensorbench(5, 1754, X"E783FFE0", 1);

                run_coproc_sensorbench(1);
                report "SensorBench CPU+coprocessor x2 completion cycles: " &
                       to_string(cycles_since_reset);
                check_coproc_sensorbench(39, 3090, X"45B8D218", 2);

                run_coproc_sensorbench(2);
                report "SensorBench CPU+coprocessor x3 completion cycles: " &
                       to_string(cycles_since_reset);
                check_coproc_sensorbench(52, 3601, X"09ACC007", 3);
            end if;
        end loop;

        test_runner_cleanup(runner);
    end process;
end architecture;
