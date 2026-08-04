library ieee;
use ieee.std_logic_1164.all;

use work.riscv.all;
use work.implementation.all;

library vunit_lib;
context vunit_lib.vunit_context;

entity system_memory_interconnect_tb is
    generic (runner_cfg : string);
end entity;

architecture tb of system_memory_interconnect_tb is
    constant CLOCK_PERIOD : time := 10 ns;
    signal clk : std_logic := '0';
    signal core_addr : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := MEMORY_START;
    signal core_write_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := X"12345678";
    signal core_write_en : std_logic := '0';
    signal core_write_width : natural range 1 to 4 := 4;
    signal core_read_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal core_valid : std_logic;

    signal rom_addr : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal rom_read_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := X"A0A1A2A3";
    signal rom_valid : std_logic := '0';

    signal dmem_addr : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal dmem_read_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := X"B0B1B2B3";
    signal dmem_valid : std_logic := '0';
    signal dmem_write_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal dmem_write_en : std_logic;
    signal dmem_write_width : natural range 1 to 4;

    signal io_addr : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal io_write_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal io_write_en : std_logic;
    signal io_read_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0) := X"C0C1C2C3";
    signal io_hit : std_logic := '0';
begin
    clk <= not clk after CLOCK_PERIOD / 2;

    dut: entity work.system_memory_interconnect
        port map (
            clk => clk,
            core_addr => core_addr,
            core_write_data => core_write_data,
            core_write_en => core_write_en,
            core_write_width => core_write_width,
            core_read_data => core_read_data,
            core_valid => core_valid,
            rom_addr => rom_addr,
            rom_read_data => rom_read_data,
            rom_valid => rom_valid,
            dmem_addr => dmem_addr,
            dmem_read_data => dmem_read_data,
            dmem_valid => dmem_valid,
            dmem_write_data => dmem_write_data,
            dmem_write_en => dmem_write_en,
            dmem_write_width => dmem_write_width,
            io_addr => io_addr,
            io_write_data => io_write_data,
            io_write_en => io_write_en,
            io_read_data => io_read_data,
            io_hit => io_hit
        );

    main: process
    begin
        test_runner_setup(runner, runner_cfg);

        while test_suite loop
            core_write_en <= '0';
            rom_valid <= '0';
            dmem_valid <= '0';
            io_hit <= '0';
            wait for 1 ns;

            if run("Read mux selects DMEM ROM and IO") then
                dmem_valid <= '1';
                wait for 1 ns;
                check_equal(core_valid, '1');
                check_equal(core_read_data, std_logic_vector'(X"B0B1B2B3"));

                dmem_valid <= '0';
                rom_valid <= '1';
                wait for 1 ns;
                check_equal(core_valid, '1');
                check_equal(core_read_data, std_logic_vector'(X"A0A1A2A3"));

                rom_valid <= '0';
                io_hit <= '1';
                wait for 1 ns;
                check_equal(core_valid, '1');
                check_equal(core_read_data, std_logic_vector'(X"C0C1C2C3"));
                wait for 1 ns;

            elsif run("Write routing preserves data and width") then
                dmem_valid <= '1';
                core_write_en <= '1';
                core_write_width <= 2;
                wait for 1 ns;
                check_equal(dmem_write_en, '1');
                check_equal(io_write_en, '0');
                check_equal(dmem_write_data, core_write_data);
                check_equal(dmem_write_width, 2);

                dmem_valid <= '0';
                io_hit <= '1';
                wait for 1 ns;
                check_equal(dmem_write_en, '0');
                check_equal(io_write_en, '1');
                check_equal(io_write_data, core_write_data);

            elsif run("Core address fans out to all mapped targets") then
                core_addr <= X"81234567";
                wait for 1 ns;
                check_equal(rom_addr, core_addr);
                check_equal(dmem_addr, core_addr);
                check_equal(io_addr, core_addr);
                check_equal(core_valid, '0');
            
            elsif run("Read priority is IO then ROM then DMEM") then
                dmem_valid <= '1';
                rom_valid <= '1';
                io_hit <= '1';
                wait for 1 ns;
                check_equal(core_valid, '1');
                check_equal(core_read_data, std_logic_vector'(X"C0C1C2C3"), "IO did not have read priority");

                io_hit <= '0';
                wait for 1 ns;
                check_equal(core_read_data, std_logic_vector'(X"A0A1A2A3"), "ROM did not have priority over DMEM");

                rom_valid <= '0';
                wait for 1 ns;
                check_equal(core_read_data, std_logic_vector'(X"B0B1B2B3"), "DMEM was not selected");

            elsif run("IO hit prevents a simultaneous DMEM write") then
                dmem_valid <= '1';
                io_hit <= '1';
                core_write_en <= '1';
                wait for 1 ns;
                check_equal(io_write_en, '1', "IO write was not enabled");
                check_equal(dmem_write_en, '0', "IO write leaked into DMEM");
                check_equal(io_write_data, core_write_data, "IO write data was incorrect");
                core_write_en <= '0';

            elsif run("Unmapped access remains invalid and disables writes") then
                dmem_valid <= '0';
                rom_valid <= '0';
                io_hit <= '0';
                core_write_en <= '1';
                wait for 1 ns;
                check_equal(core_valid, '0', "Unmapped address was marked valid");
                check_equal(dmem_write_en, '0', "Unmapped address enabled DMEM write");
                check_equal(io_write_en, '0', "Unmapped address enabled IO write");
                core_write_en <= '0';

            elsif run("Presentation read priority") then
                dmem_valid <= '1';
                rom_valid <= '1';
                io_hit <= '1';
                wait for 10 ns;
                check_equal(core_read_data,std_logic_vector'(X"C0C1C2C3"));

                io_hit <= '0';
                wait for 10 ns;
                check_equal(core_read_data,std_logic_vector'(X"A0A1A2A3"));

                rom_valid <= '0';
                wait for 10 ns;
                check_equal(core_read_data,std_logic_vector'(X"B0B1B2B3"));

            elsif run("Presentation write routing") then
                core_write_en <= '1';

                dmem_valid <= '1';
                io_hit <= '0';
                wait for 10 ns;
                check_equal(dmem_write_en,'1');
                check_equal(io_write_en,'0');

                dmem_valid <= '0';
                io_hit <= '1';
                wait for 10 ns;
                check_equal(dmem_write_en,'0');
                check_equal(io_write_en,'1');

                dmem_valid <= '1';
                io_hit <= '1';
                wait for 10 ns;
                check_equal(dmem_write_en,'0');
                check_equal(io_write_en,'1');

                core_write_en <= '0';
                wait for 10 ns;
                check_equal(dmem_write_en,'0');
                check_equal(io_write_en,'0');
                        end if;
        end loop;

        test_runner_cleanup(runner);
    end process;
end architecture;
