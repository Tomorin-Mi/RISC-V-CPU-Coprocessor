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

        io_hit : out std_logic;
        switches : in std_logic_vector (15 downto 0);
        sevenseg_value : out std_logic_vector (15 downto 0);
        leds : out std_logic_vector (15 downto 0)
    );
end io_controller;

architecture behavioural of io_controller is
    signal sevenseg_reg : std_logic_vector (15 downto 0) := (others => '0');
    signal led_reg : std_logic_vector (15 downto 0) := (others => '0');

    type io_array_t is array (0 to 31) of std_logic_vector (7 downto 0);
    signal io_read_array : io_array_t;

    signal io_valid : std_logic;
begin
    sevenseg_value <= sevenseg_reg;
    leds <= led_reg;

    io_read_array <= (
        (others => '0'),
        (others => '0'),
        (others => '0'),
        (others => '0'),
        (others => '0'),
        switches(7 downto 0),
        switches(15 downto 8),
        others => (others => '0')
    );

    io_valid <= '1' when unsigned'(X"4001") <= unsigned(addr) and (unsigned(addr) + (op_width - 1)) <= unsigned'(X"4006") else '0';
    io_hit <= io_valid;

    reads: process (addr, io_read_array, io_valid, op_width)
        variable read_buffer : std_logic_vector (31 downto 0);
    begin
        if (?? io_valid) then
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

    -- That array trick works for reads, but not writes.
    writes: process (clk, rst, addr, write_data)
        variable target_base_addr : unsigned (REGISTER_WIDTH - 1 downto 0);
    begin
        if rst = '1' then
            sevenseg_reg <= (others => '0');
            led_reg <= (others => '0');
        elsif rising_edge(clk) then
            if (?? write_en) and (?? io_valid) then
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
                            when others =>
                                assert false report "Attempted to write to an MMIO register that was either invalid or read-only." severity warning;
                        end case;
                    end if;
                end loop;
            end if;
        end if;
    end process;
end architecture;