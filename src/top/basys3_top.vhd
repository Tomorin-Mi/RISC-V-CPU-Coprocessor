-- Basys3 top-level module.
-- Written by z5535409 for the UNSW COMP3211 Design Project, 2026 T2.
--
-- This file currently integrates the board I/O and execution-control
-- components.
--
-- TODO(integration):
--   - Instantiate the processor core once its clock-enable interface
--     has been agreed upon.
--   - Instantiate instruction and data memory after the board-level
--     memory components have been merged.

library ieee;
use ieee.std_logic_1164.all;

use work.riscv.all;

entity basys3_top is
    generic (
        -- 20 ms at the Basys3 100 MHz clock.
        BUTTON_STABLE_CYCLES : positive := 2000000;

        -- Refresh each seven-segment digit every 0.25 ms.
        CYCLES_PER_DIGIT : positive := 25000
    );
    port (
        -- Basys3 100 MHz clock.
        clk : in std_logic;

        -- Physical push buttons.
        reset_button : in std_logic;
        run_button : in std_logic;
        step_button : in std_logic;

        -- Physical switches and LEDs.
        switches : in std_logic_vector(15 downto 0);
        leds : out std_logic_vector(15 downto 0);

        -- Four-digit seven-segment display.
        anode : out std_logic_vector(3 downto 0);
        segment : out std_logic_vector(6 downto 0);
        decimal_point : out std_logic
    );
end entity;

architecture structural of basys3_top is
    -- Conditioned button signals.
    signal run_button_level : std_logic;
    signal run_button_pulse : std_logic;
    signal step_button_level : std_logic;
    signal step_button_pulse : std_logic;

    -- Processor execution control.
    signal core_enable : std_logic;
    signal core_running : std_logic;

    -- Processor instruction-memory interface.
    signal core_imem_addr : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal core_imem_data : std_logic_vector(INSTRUCTION_WIDTH - 1 downto 0);
    signal core_imem_valid : std_logic;

    -- Processor data-memory interface.
    signal core_dmem_addr : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal core_dmem_read_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal core_dmem_valid : std_logic;
    signal core_dmem_write_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal core_dmem_write_en : std_logic;
    signal core_dmem_write_width : natural range 1 to 4;

    -- External data-memory side of the interconnect.
    signal memory_addr : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal memory_read_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal memory_valid : std_logic;
    signal memory_write_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal memory_write_en : std_logic;
    signal memory_write_width : natural range 1 to 4;

    signal rom_data_addr : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal rom_data_read_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal rom_data_valid : std_logic;

    signal coproc_mem_addr : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal coproc_mem_read_data : std_logic_vector(7 downto 0);
    signal coproc_mem_write_en : std_logic;
    signal coproc_mem_write_data : std_logic_vector(7 downto 0);

    -- I/O side of the interconnect.
    signal io_addr : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal io_write_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal io_write_en : std_logic;
    signal io_read_data : std_logic_vector(REGISTER_WIDTH - 1 downto 0);
    signal io_hit : std_logic;
    signal display_overflow : std_logic;
begin
    -- The decimal point is unused and active-low, so keep it off.
    decimal_point <= '1';

    run_button_conditioner: entity work.button_conditioner
        generic map (
            STABLE_CYCLES => BUTTON_STABLE_CYCLES
        )
        port map (
            clk => clk,
            rst => reset_button,
            button_raw => run_button,
            button_level => run_button_level,
            pressed_pulse => run_button_pulse
        );

    step_button_conditioner: entity work.button_conditioner
        generic map (
            STABLE_CYCLES => BUTTON_STABLE_CYCLES
        )
        port map (
            clk => clk,
            rst => reset_button,
            button_raw => step_button,
            button_level => step_button_level,
            pressed_pulse => step_button_pulse
        );

    execution_controller_inst: entity work.execution_controller
        port map (
            clk => clk,
            rst => reset_button,
            run_toggle_pulse => run_button_pulse,
            step_pulse => step_button_pulse,
            core_enable => core_enable,
            running_out => core_running
        );

    core_inst: entity work.core
        port map (
            clk => clk,
            rst => reset_button,
            clk_en => core_enable,
            instr_mem_addr => core_imem_addr,
            instr_mem_data => core_imem_data,
            instr_mem_valid => core_imem_valid,
            data_mem_addr => core_dmem_addr,
            data_mem_data => core_dmem_read_data,
            data_mem_valid => core_dmem_valid,
            data_mem_write_en => core_dmem_write_en,
            data_mem_write_data => core_dmem_write_data,
            data_mem_write_width => core_dmem_write_width,
            coproc_mem_addr => coproc_mem_addr,
            coproc_mem_read_data => coproc_mem_read_data,
            coproc_mem_write_en => coproc_mem_write_en,
            coproc_mem_write_data => coproc_mem_write_data
        );

    program_rom_inst: entity work.program_rom
        port map (
            instr_addr => core_imem_addr,
            instr_data => core_imem_data,
            instr_valid => core_imem_valid,
            data_addr => rom_data_addr,
            data_read_data => rom_data_read_data,
            data_valid => rom_data_valid
        );

    system_memory_interconnect_inst: entity work.system_memory_interconnect
        port map (
            clk => clk,
            core_addr => core_dmem_addr,
            core_write_data  => core_dmem_write_data,
            core_write_en => core_dmem_write_en,
            core_write_width => core_dmem_write_width,
            core_read_data => core_dmem_read_data,
            core_valid => core_dmem_valid,

            rom_addr => rom_data_addr,
            rom_read_data => rom_data_read_data,
            rom_valid => rom_data_valid,

            dmem_addr => memory_addr,
            dmem_read_data => memory_read_data,
            dmem_valid => memory_valid,
            dmem_write_data => memory_write_data,
            dmem_write_en => memory_write_en,
            dmem_write_width => memory_write_width,

            io_addr => io_addr,
            io_write_data => io_write_data,
            io_write_en => io_write_en,
            io_read_data => io_read_data,
            io_hit => io_hit
        );

    shared_dmem_inst: entity work.shared_dmem
        port map (
            clk => clk,
            cpu_addr => memory_addr,
            cpu_read_data => memory_read_data,
            cpu_valid => memory_valid,
            cpu_write_en => memory_write_en,
            cpu_write_data => memory_write_data,
            cpu_write_width => memory_write_width,
            coproc_addr => coproc_mem_addr,
            coproc_read_data => coproc_mem_read_data,
            coproc_write_en => coproc_mem_write_en,
            coproc_write_data => coproc_mem_write_data
        );

    io_subsystem_inst: entity work.io_subsystem
        generic map (
            CYCLES_PER_DIGIT => CYCLES_PER_DIGIT
        )
        port map (
            clk => clk,
            rst => reset_button,
            addr => io_addr,
            write_data => io_write_data,
            write_en => io_write_en,
            read_data => io_read_data,
            io_hit => io_hit,
            switches_raw => switches,
            leds => leds,
            anode => anode,
            segment => segment,
            display_overflow => display_overflow
        );

end architecture;
