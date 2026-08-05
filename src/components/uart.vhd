-- Uart controller.
--   - Written by z5488646 for the UNSW COMP3211 Design Project, 26T2.
--
-- This entity is the one actually responsible for interfacing with the TX and RX pins.
-- It assumes it's plugged into a FIFO such that it knows when data is available, can
-- dequeue it with a signal, and can enqueue data also with a signal.

library ieee;
use ieee.std_logic_1164.all;

entity uart is
    port (
        clk : in std_logic;
        rst : in std_logic;
        tx : out std_logic;
        rx : in std_logic;
        data_in : std_logic_vector (7 downto 0);
        data_avail : in std_logic;
        data_in_dequeue : out std_logic;
        data_out : out std_logic_vector (7 downto 0);
        data_out_enqueue : out std_logic
    );
end entity;

architecture rtl of uart is
    -- TODO don't hardcode this.
    constant BAUD : natural := 9600;
    -- This needs to be changed whenever the clock period gets changed.
    constant FREQ : natural := 20_000_000;

    constant CLOCK_DIV_THRESH : natural := FREQ / BAUD;

    signal tx_clk_counter : natural range 0 to CLOCK_DIV_THRESH - 1;
    -- The 'A' in UART is asynchronous. Recieve is potentially skewed from transmission.
    signal rx_clk_counter : natural range 0 to CLOCK_DIV_THRESH - 1;

    -- Since there are four 'segments' here, idle, preamble, data, and stop,
    -- this fits nicely into an FSM.
    type uart_state is (
        IDLE,
        START,
        DATA,
        STOP
    );

    signal tx_state : uart_state := IDLE;
    -- We can re-use this in the end to ensure we send two logic highs - this allows
    -- idle to use the un-divided clock when proceeding to START.
    signal tx_idx : natural range 0 to 7 := 0;
    signal tx_reg : std_logic;
    signal data_reg : std_logic_vector (7 downto 0) := "01000001"; -- 'A'
    
    -- RX state is the same. We present the last read byte on transition out of stop.
    signal rx_state : uart_state := IDLE;
    signal rx_idx : natural range 0 to 7 := 0;
    signal rx_reg : std_logic_vector (7 downto 0);
begin
    tx <= tx_reg;

    data_in_dequeue <= '1' when tx_state = IDLE and (data_avail = '1') and not (rst = '1') else '0';
    data_out_enqueue <= '1' when rx_state = STOP and rx_idx = 1 and rx_clk_counter = CLOCK_DIV_THRESH - 1 and not (rst = '1') else '0';
    data_out <= rx_reg;

    -- Transmission is an FSM. We start in an IDLE state, holding the line high (allegedly a relic
    -- from telephony where a high idle signal allows the line to tell if it is damaged) until we
    -- are presented with some data. We then pull the line low for a clock, transmit our bits, then
    -- our end marker of two consecutive highs.

    -- Ordinarily we'd divide clk down to a clk_slow signal, but Vivado can't synthesize nested rising
    -- edges, and dealing with multiple clock sources in one FSM gets messy, so instead we'll use the
    -- counter that would otherwise be used to control the clk_slow signal as a marker of when to
    -- proceed to the next step in the sequence.
    tx_proc: process (all) begin
        if rising_edge(clk) then
            if rst = '1' then
                tx_state <= IDLE;
                tx_reg <= '1';
                tx_idx <= 0;
                tx_clk_counter <= 0;
                data_reg <= (others => '0');
            else
                case tx_state is
                    when IDLE =>
                        tx_reg <= '1';
                        tx_clk_counter <= 0;
                        tx_idx <= 0;

                        if (data_avail = '1') then
                            tx_state <= START;
                        end if;

                        data_reg <= data_in;
                    when START =>
                        tx_reg <= '0';
                        if tx_clk_counter = CLOCK_DIV_THRESH - 1 then
                            tx_clk_counter <= 0;
                            tx_state <= DATA;
                        else
                            tx_clk_counter <= tx_clk_counter + 1;
                            tx_state <= START;
                        end if;
                    when DATA =>
                        tx_reg <= data_reg(tx_idx);

                        if tx_clk_counter = CLOCK_DIV_THRESH - 1 then
                            tx_clk_counter <= 0;
                            if tx_idx = 7 then
                                tx_state <= STOP;
                                tx_idx <= 0;
                            else
                                tx_idx <= tx_idx + 1;
                            end if;
                        else
                            tx_clk_counter <= tx_clk_counter + 1;
                        end if;
                    
                    when STOP =>
                        tx_reg <= '1';
                        if tx_clk_counter = CLOCK_DIV_THRESH - 1 then
                            tx_clk_counter <= 0;
                            if tx_idx = 1 then
                                tx_state <= IDLE;
                                tx_idx <= 0;
                            else
                                tx_idx <= tx_idx + 1;
                            end if;
                        else
                            tx_clk_counter <= tx_clk_counter + 1;
                        end if;
                    when others =>
                        tx_state <= IDLE;
                end case;
            end if;
        end if;
    end process;

    rx_proc: process (all) begin
        if rising_edge(clk) then
            if rst = '1' then
                rx_state <= IDLE;
                rx_reg <= (others => '0');
                rx_idx <= 0;
                rx_clk_counter <= 0;
            else
                case rx_state is
                    when IDLE =>
                        rx_reg <= (others => '0');
                        rx_clk_counter <= 0;
                        rx_idx <= 0;

                        if (rx = '0') then
                            rx_state <= START;
                        end if;
                    when START =>
                        rx_reg <= (others => '0');

                        -- A small hiccup here: If we get triggered by noise, which
                        -- remains entirely possible even in the relatively contained
                        -- environment of the Basys3's PCB between the FTDI chip and
                        -- the FPGA, we will need to revert to idle.
                        if rx_clk_counter = CLOCK_DIV_THRESH / 2 then
                            -- Oops - back to IDLE.
                            if rx = '1' then
                                rx_state <= IDLE;
                            else
                                rx_clk_counter <= rx_clk_counter + 1;
                            end if;
                        elsif rx_clk_counter = CLOCK_DIV_THRESH - 1 then
                            rx_clk_counter <= 0;
                            rx_state <= DATA;
                        else
                            rx_clk_counter <= rx_clk_counter + 1;
                            rx_state <= START;
                        end if;
                    when DATA =>
                        if rx_clk_counter = CLOCK_DIV_THRESH / 2 then
                            rx_reg(rx_idx) <= rx;
                            rx_clk_counter <= rx_clk_counter + 1;
                        elsif rx_clk_counter = CLOCK_DIV_THRESH - 1 then
                            rx_clk_counter <= 0;
                            if rx_idx = 7 then
                                rx_state <= STOP;
                                rx_idx <= 0;
                            else
                                rx_idx <= rx_idx + 1;
                            end if;
                        else
                            rx_clk_counter <= rx_clk_counter + 1;
                        end if;
                    
                    when STOP =>
                        if rx_clk_counter = CLOCK_DIV_THRESH - 1 then
                            rx_clk_counter <= 0;
                            if rx_idx = 1 then
                                rx_state <= IDLE;
                                rx_idx <= 0;
                            else
                                rx_idx <= rx_idx + 1;
                            end if;
                        else
                            rx_clk_counter <= rx_clk_counter + 1;
                        end if;
                    when others =>
                        rx_state <= IDLE;
                end case;
            end if;
        end if;
    end process;
end architecture;