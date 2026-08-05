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
use work.implementation.all;
use work.assignment.all;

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
        segment : out std_logic_vector(0 to 6);
        decimal_point : out std_logic;

        -- UART.
        uart_rx : in std_logic;
        uart_tx : out std_logic
    );
end entity;

architecture structural of basys3_top is
    component board_instruction_memory is
        generic (
            imem_contents : imem_init_vec_t
        );
        port (
            instr_mem_addr : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            instr_mem_data : out std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0);
            instr_mem_valid : out std_logic
        );
    end component;

    component board_data_memory is
        generic (
            memory_size : positive
        );
        port (
            clk : in std_logic;
            addr : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            read_data : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            read_data_valid : out std_logic;
            write_data : in std_logic_vector (INSTRUCTION_WIDTH - 1 downto 0);
            write_en : in std_logic;
            write_width : in natural range 1 to 4
        );
    end component;

    component core is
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
            -- Basys3 IO ports. These can be stubbed if the synthesis target is not the
            -- aforementioned.
            sw : in std_logic_vector (15 downto 0);
            led : out std_logic_vector (15 downto 0);
            display_register : out std_logic_vector (15 downto 0);
            uart_rx : in std_logic;
            uart_tx : out std_logic
        );
    end component;

    component sevenseg_driver is
        generic (
            CYCLES_PER_DIGIT : positive := 25000
        );
        port (
            clk : in std_logic;
            rst : in std_logic;
            value : in std_logic_vector (15 downto 0);
            anode : out std_logic_vector (3 downto 0);
            segment : out std_logic_vector (6 downto 0)
        );
    end component;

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

    signal seven_segment_value : std_logic_vector (15 downto 0);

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


    sevenseg_driver_inst: sevenseg_driver generic map (
        CYCLES_PER_DIGIT => CYCLES_PER_DIGIT
    )
     port map(
        clk => clk,
        rst => reset_button,
        value => seven_segment_value,
        anode => anode,
        segment => segment
    );

    -- The core currently has no clock-enable input. Do not gate the
    -- physical clock with core_enable; the core should instead use it
    -- as a synchronous clock-enable for its state-holding components.
    core_inst: core port map (
        clk => clk,
        rst => reset_button,
        instr_mem_addr => core_imem_addr,
        instr_mem_data => core_imem_data,
        instr_mem_valid => core_imem_valid,
        data_mem_addr => core_dmem_addr,
        data_mem_data => core_dmem_read_data,
        data_mem_valid => core_dmem_valid,
        data_mem_write_en => core_dmem_write_en,
        data_mem_write_data => core_dmem_write_data,
        data_mem_write_width => core_dmem_write_width,
        sw => switches,
        led => open,
        display_register => seven_segment_value,
        uart_rx => uart_rx,
        uart_tx => uart_tx
    );

    leds <= seven_segment_value;

    board_instruction_memory_inst: board_instruction_memory generic map (
        imem_contents => IMEM_INIT_ACTIVE_PROGRAM
    ) port map (
        instr_mem_addr => core_imem_addr,
        instr_mem_data => core_imem_data,
        instr_mem_valid => core_imem_valid 
    );

    board_data_memory_inst: board_data_memory generic map (
        memory_size => synth_memory_size
    ) port map (
        clk => clk,
        addr => core_dmem_addr,
        read_data => core_dmem_read_data,
        read_data_valid => core_dmem_valid,
        write_data => core_dmem_write_data,
        write_en => core_dmem_write_en,
        write_width => core_dmem_write_width
    );

end architecture;