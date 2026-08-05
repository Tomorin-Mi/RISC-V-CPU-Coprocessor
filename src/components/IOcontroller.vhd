library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;

entity io_controller is
    port (
        clk : in std_logic;
        rst : in std_logic;
        addr : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        write_data : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        write_en : in std_logic;
        read_data : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        op_width : in natural range 1 to 4;
        read_en : in std_logic;

        io_hit : out std_logic;
        switches : in std_logic_vector (15 downto 0);
        sevenseg_value : out std_logic_vector (15 downto 0);
        leds : out std_logic_vector (15 downto 0);
        uart_rx : in std_logic;
        uart_tx : out std_logic;
        coproc_busy : in std_logic
    );
end io_controller;

architecture behavioural of io_controller is
    signal sevenseg_reg : std_logic_vector (15 downto 0) := (others => '0');
    signal led_reg : std_logic_vector (15 downto 0) := (others => '0');

    type io_array_t is array (0 to 31) of std_logic_vector (7 downto 0);
    signal io_read_array : io_array_t;

    signal io_valid : std_logic;

    -- Uart helpers.
    component uart is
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
    end component;

    component fifo is
        generic (
            elem_len : positive;
            queue_len : positive
        );
        port (
            clk : in std_logic;
            rst : in std_logic;
            in_data : in std_logic_vector (elem_len - 1 downto 0);
            out_data : out std_logic_vector (elem_len - 1 downto 0);
            full : out std_logic;
            empty : out std_logic;
            out_shift_en : in std_logic;
            in_shift_en : in std_logic
        );
    end component;

    constant UART_QUEUE_LEN : positive := 16;

    signal uart_rx_dequeue_en : std_logic;
    signal uart_rx_enqueue_en : std_logic;
    signal uart_tx_dequeue_en : std_logic;
    signal uart_tx_enqueue_en : std_logic;
    signal uart_rx_empty : std_logic;
    signal uart_rx_full : std_logic;
    signal uart_tx_empty : std_logic;
    signal uart_tx_full : std_logic;
    signal uart_rx_queue_data_out : std_logic_vector (7 downto 0);
    signal uart_rx_queue_data_in : std_logic_vector (7 downto 0);
    signal uart_tx_queue_data_out : std_logic_vector (7 downto 0);
    signal uart_tx_queue_data_in : std_logic_vector (7 downto 0);
begin
    sevenseg_value <= sevenseg_reg;
    leds <= led_reg;

    uart_inst: uart port map (
        clk => clk,
        rst => rst,
        tx => uart_tx,
        rx => uart_rx,
        data_in => uart_tx_queue_data_out,
        data_avail => not uart_tx_empty,
        data_in_dequeue => uart_tx_dequeue_en,
        data_out => uart_rx_queue_data_in,
        data_out_enqueue => uart_rx_enqueue_en
    );

    uart_rx_fifo: fifo generic map (
        elem_len => 8,
        queue_len => UART_QUEUE_LEN
    ) port map (
        clk => clk,
        rst => rst,
        in_data => uart_rx_queue_data_in,
        out_data => uart_rx_queue_data_out,
        full => uart_rx_full,
        empty => uart_rx_empty,
        out_shift_en => uart_rx_dequeue_en,
        in_shift_en => uart_rx_enqueue_en
    );

    uart_tx_fifo: fifo generic map (
        elem_len => 8,
        queue_len => UART_QUEUE_LEN
    ) port map (
        clk => clk,
        rst => rst,
        in_data => uart_tx_queue_data_in,
        out_data => uart_tx_queue_data_out,
        full => uart_tx_full,
        empty => uart_tx_empty,
        out_shift_en => uart_tx_dequeue_en,
        in_shift_en => uart_tx_enqueue_en
    );

    io_read_array <= (
        (others => '0'),
        (others => '0'),
        (others => '0'),
        (others => '0'),
        (others => '0'),
        switches(7 downto 0),
        switches(15 downto 8),
        (others => '0'),
        uart_rx_queue_data_out,
        -- TODO parameterise this.
        uart_rx_full & uart_rx_empty & uart_tx_full & uart_tx_empty & '0' & '0' & '0' & '0',
        '0' & '0' & '0' & '0' & '0' & '0' & '0' & coproc_busy,
        others => (others => '0')
    );

    io_valid <= '1' when unsigned'(X"4001") <= unsigned(addr) and (unsigned(addr) + (op_width - 1)) <= unsigned'(X"4006") else '0';
    io_hit <= io_valid;

    reads: process (addr, io_read_array, io_valid, op_width)
        variable read_buffer : std_logic_vector (31 downto 0);
    begin
        if (io_valid = '1') then
            read_buffer(31 downto 24) := io_read_array(to_integer(unsigned(addr(3 downto 0))) + 0);
            read_buffer(23 downto 16) := io_read_array(to_integer(unsigned(addr(3 downto 0))) + 1);
            read_buffer(15 downto  8) := io_read_array(to_integer(unsigned(addr(3 downto 0))) + 2);
            read_buffer( 7 downto  0) := io_read_array(to_integer(unsigned(addr(3 downto 0))) + 3);

            if op_width < 4 then
                read_buffer( 8 * (4 - op_width) - 1 downto 0) := (others => '0');
            end if;

            read_data <= read_buffer;

        else
            read_data <= (others => '0');
        end if;
    end process;

    uart_queue_ctrl: process (clk, rst, addr, write_en, read_en)
        variable rx_dequeue_candidate : std_logic := '0';
        variable tx_enqueue_candidate : std_logic := '0';
    begin
        if rising_edge(clk) then
            -- We need to control the UART queue signals here, which is done
            -- separately to the rest of the IO block to keep it modular.
            if rst = '1' then
                uart_rx_dequeue_en <= '0';
                uart_tx_enqueue_en <= '0';
            else
                -- Technically the CPU is not able to simultaneously load and
                -- store. However, the UART module itself is able to simultaneously
                -- transmit and recieve, hence we allow these to occur in parallel.
                if read_en = '1' and unsigned(addr) <= unsigned(IO_UART_RX) and unsigned(IO_UART_RX) <= (unsigned(addr) + op_width) then
                    rx_dequeue_candidate := '1';
                end if;

                if write_en = '1' and unsigned(addr) <= unsigned(IO_UART_TX) and unsigned(IO_UART_TX) <= (unsigned(addr) + op_width) then
                    tx_enqueue_candidate := '1';
                end if;

                uart_rx_dequeue_en <= rx_dequeue_candidate;
                uart_tx_enqueue_en <= tx_enqueue_candidate;
            end if;
        end if;
    end process;

    -- That array trick works for reads, but not writes.
    writes: process (clk, rst, addr, write_data)
        variable target_base_addr : unsigned (REGISTER_WIDTH - 1 downto 0);
    begin
        if rst = '1' then
            sevenseg_reg <= (others => '0');
            led_reg <= (others => '0');
            uart_tx_queue_data_in <= (others => '0');
        elsif rising_edge(clk) then
            if (write_en = '1') and (io_valid = '1') then
                target_base_addr := unsigned(addr) - unsigned(IO_BASE);
                for i in 0 to 3 loop
                    if i < op_width then
                        assert false report "Attempting write to address " & to_string(target_base_addr + i) & " in IO controller" severity warning;

                        case (to_integer(target_base_addr) + i) is
                            when 1 =>
                                sevenseg_reg(7 downto 0) <= write_data(7 + 8*i downto 8*i);
                            when 2 =>
                                sevenseg_reg(15 downto 8) <= write_data(7 + 8*i downto 8*i);
                            when 3 =>
                                led_reg(7 downto 0) <= write_data(7 + 8*i downto 8*i);
                            when 4 =>
                                led_reg(15 downto 8) <= write_data(7 + 8*i downto 8*i);
                            when 7 =>
                                uart_tx_queue_data_in <= write_data(7 + 8*i downto 8*i);
                            when others =>
                                assert false report "Attempted to write to an MMIO register that was either invalid or read-only." severity warning;
                        end case;
                    end if;
                end loop;
            end if;
        end if;
    end process;
end architecture;