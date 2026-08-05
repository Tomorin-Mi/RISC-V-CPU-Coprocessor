library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;

library vunit_lib;
context vunit_lib.vunit_context;

entity basys3_top_tb is
    generic (runner_cfg : string);
end entity;

architecture tb of basys3_top_tb is
    constant CLOCK_PERIOD : time := 10 ns;

    signal clk : std_logic := '0';
    signal reset_button : std_logic := '1';
    signal run_button : std_logic := '0';
    signal step_button : std_logic := '0';
    signal switches : std_logic_vector(15 downto 0) := (others => '0');
    signal leds : std_logic_vector(15 downto 0);
    signal anode : std_logic_vector(3 downto 0);
    signal segment : std_logic_vector(6 downto 0);
    signal decimal_point : std_logic;

    signal pc_spy : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal core_enable_spy : std_logic;
    signal core_running_spy : std_logic;
    signal reg_file_spy : regfile_arr_t;
    signal sevenseg_binary_spy : std_logic_vector(15 downto 0);
begin
    clk <= not clk after CLOCK_PERIOD / 2;

    dut: entity work.basys3_top
        generic map (
            BUTTON_STABLE_CYCLES => 1,
            CYCLES_PER_DIGIT => 2
        )
        port map (
            clk => clk,
            reset_button => reset_button,
            run_button => run_button,
            step_button => step_button,
            switches => switches,
            leds => leds,
            anode => anode,
            segment => segment,
            decimal_point => decimal_point,
            uart_rx => '1',
            uart_tx => open
        );

    pc_spy <= << signal .basys3_top_tb.dut.core_inst.pc :
        std_logic_vector(REGISTER_WIDTH - 1 downto 0) >>;
    core_enable_spy <= << signal .basys3_top_tb.dut.core_enable : std_logic >>;
    core_running_spy <= << signal .basys3_top_tb.dut.core_running : std_logic >>;
    reg_file_spy <= << signal .basys3_top_tb.dut.core_inst.register_file_inst.regfile_arr :
        regfile_arr_t >>;
    sevenseg_binary_spy <= << signal .basys3_top_tb.dut.seven_segment_value :
        std_logic_vector(15 downto 0) >>;

    main: process
        procedure wait_cycles(count : positive) is
        begin
            for i in 1 to count loop
                wait until rising_edge(clk);
                wait for 1 ps;
            end loop;
        end procedure;
    begin
        test_runner_setup(runner, runner_cfg);

        while test_suite loop
            if run("Board runs SensorBenchmark through coprocessor and mapped IO") then
                reset_button <= '1';
                run_button <= '0';
                step_button <= '0';
                switches <= (others => '0');
                wait_cycles(3);
                reset_button <= '0';
                wait_cycles(6);

                check_equal(pc_spy, RESET_VECTOR, "CPU advanced while paused");
                check_equal(core_running_spy, '0');
                check_equal(decimal_point, '1');

                -- One conditioned step must advance exactly one CPU cycle.
                step_button <= '1';
                wait until core_enable_spy = '1' for CLOCK_PERIOD * 12;
                wait_cycles(1);
                step_button <= '0';
                wait_cycles(6);
                check_equal(
                    unsigned(pc_spy),
                    unsigned(RESET_VECTOR) + 4,
                    "Single-step did not advance exactly one CPU cycle");
                check_equal(core_running_spy, '0');

                -- Toggle continuous execution on with the conditioned run button.
                run_button <= '1';
                wait until core_running_spy = '1' for CLOCK_PERIOD * 12;
                wait until falling_edge(clk);
                run_button <= '0';

                wait until unsigned(reg_file_spy(21)) = 1
                    for CLOCK_PERIOD * 10000;
                check_equal(unsigned(reg_file_spy(21)), 1,
                    "Board SensorBenchmark did not report PASS");

                wait_cycles(24);
                check_equal(unsigned(reg_file_spy(18)), 5,
                    "Incorrect board alarm count");
                check_equal(unsigned(reg_file_spy(19)), 1754,
                    "Incorrect board risk sum");
                check_equal(unsigned(reg_file_spy(20)), unsigned'(X"E783FFE0"),
                    "Incorrect board result hash");
                check_equal(unsigned(reg_file_spy(22)), 1,
                    "Incorrect board sensitivity");
                check_equal(unsigned(sevenseg_binary_spy), 5,
                    "Seven-segment register did not receive alarm count");
                check_equal(leds, std_logic_vector'(X"0000"),
                    "LED page zero was incorrect");

                -- SW[3:2] selects page three; the x1 alarm mask is 0x03E0.
                switches <= X"000C";
                wait until leds = X"03E0" for CLOCK_PERIOD * 600;
                check_equal(leds, std_logic_vector'(X"03E0"),
                    "LED page-three alarm mask was incorrect");
            end if;
        end loop;

        test_runner_cleanup(runner);
    end process;
end architecture;
