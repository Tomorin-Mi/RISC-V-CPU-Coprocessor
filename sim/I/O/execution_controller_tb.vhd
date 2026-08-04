library ieee;
use ieee.std_logic_1164.all;

library vunit_lib;
context vunit_lib.vunit_context;

entity execution_controller_tb is
    generic (runner_cfg : string);
end entity;

architecture tb of execution_controller_tb is
    constant CLOCK_PERIOD : time := 10 ns;

    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal run_toggle_pulse : std_logic := '0';
    signal step_pulse : std_logic := '0';
    signal core_enable : std_logic;
    signal running_out : std_logic;
begin
    clk <= not clk after CLOCK_PERIOD / 2;

    uut: entity work.execution_controller
        port map (
            clk => clk,
            rst => rst,
            run_toggle_pulse => run_toggle_pulse,
            step_pulse => step_pulse,
            core_enable => core_enable,
            running_out => running_out
        );

    main: process
        procedure reset_uut is
        begin
            run_toggle_pulse <= '0';
            step_pulse <= '0';
            rst <= '1';
            wait for 1 ns;
            rst <= '0';
            wait until falling_edge(clk);
        end procedure;

        procedure toggle_run is
        begin
            wait until falling_edge(clk);
            run_toggle_pulse <= '1';
            wait until rising_edge(clk);
            wait for 1 ps;
            run_toggle_pulse <= '0';
        end procedure;
    begin
        test_runner_setup(runner, runner_cfg);

        while test_suite loop
            if run("Reset forces paused state") then
                reset_uut;
                check_equal(running_out, '0', "Controller was running after reset");
                check_equal(core_enable, '0', "Core was enabled after reset");

                toggle_run;
                check_equal(running_out, '1', "Setup did not enter running state");

                wait until falling_edge(clk);
                rst <= '1';
                wait for 1 ns;
                check_equal(running_out, '0', "Reset did not clear running state");
                check_equal(core_enable, '0', "Reset did not disable the core");

            elsif run("Run toggle starts execution") then
                reset_uut;
                run_toggle_pulse <= '1';
                wait for 1 ns;
                check_equal(running_out, '0', "State changed before rising edge");
                check_equal(core_enable, '0', "Core enabled before rising edge");

                wait until rising_edge(clk);
                wait for 1 ps;
                run_toggle_pulse <= '0';
                check_equal(running_out, '1', "Run toggle did not start execution");
                check_equal(core_enable, '1', "Core was not enabled");

                wait until rising_edge(clk);
                wait for 1 ps;
                check_equal(running_out, '1', "Running state was not retained");
                check_equal(core_enable, '1', "Core enable was not retained");

            elsif run("Second run toggle pauses execution") then
                reset_uut;
                toggle_run;
                check_equal(running_out, '1', "Setup did not enter running state");

                toggle_run;
                check_equal(running_out, '0', "Second toggle did not pause execution");
                check_equal(core_enable, '0', "Core remained enabled after pause");

            elsif run("Step enables one paused cycle") then
                reset_uut;
                step_pulse <= '1';
                wait for 1 ns;
                check_equal(core_enable, '1', "Step did not enable the core");
                check_equal(running_out, '0', "Step entered running state");

                wait until rising_edge(clk);
                wait for 1 ps;
                check_equal(core_enable, '1', "Core enable dropped during step");
                check_equal(running_out, '0', "Step changed the stored state");

                wait until falling_edge(clk);
                step_pulse <= '0';
                wait for 1 ns;
                check_equal(core_enable, '0', "Core remained enabled after step");
                check_equal(running_out, '0', "Controller did not remain paused");

            elsif run("Run toggle has priority over step") then
                reset_uut;
                run_toggle_pulse <= '1';
                step_pulse <= '1';
                wait for 1 ns;
                check_equal(core_enable, '0', "Step bypassed run-toggle priority");
                check_equal(running_out, '0', "State changed before rising edge");

                wait until rising_edge(clk);
                wait for 1 ps;
                run_toggle_pulse <= '0';
                step_pulse <= '0';
                check_equal(running_out, '1', "Controller did not enter running state");
                check_equal(core_enable, '1', "Core was not enabled");

                wait until rising_edge(clk);
                wait for 1 ps;
                check_equal(running_out, '1', "Running state was not retained");
                check_equal(core_enable, '1', "Core did not continue running");

            elsif run("Presentation run step pause sequence") then
                reset_uut;

                step_pulse <= '1';
                wait for CLOCK_PERIOD;
                check_equal(core_enable,'1',"Step did not enable the core");
                check_equal(running_out,'0',"Step changed the running state");

                step_pulse <= '0';
                wait for CLOCK_PERIOD;
                check_equal(core_enable,'0',"Core remained enabled after step");

                toggle_run;
                check_equal(running_out,'1',"Run did not start");
                check_equal(core_enable,'1',"Running core was not enabled");

                wait for CLOCK_PERIOD*3;

                toggle_run;
                check_equal(running_out,'0',"Second toggle did not pause");
                check_equal(core_enable,'0',"Paused core remained enabled");

                wait for CLOCK_PERIOD;
            end if;
        end loop;

        test_runner_cleanup(runner);
        wait;
    end process;
end architecture;