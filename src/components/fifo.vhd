-- Hardware FIFO queue.
--   - Written by z5488646 for the UNSW COMP3211 Design Project, 26T2.

library ieee;
use ieee.std_logic_1164.all;

entity fifo is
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
end entity;

architecture rtl of fifo is
    subtype elem_t is std_logic_vector (elem_len - 1 downto 0);
    type fifo_arr_t is array (0 to queue_len - 1) of elem_t;

    signal fifo_arr : fifo_arr_t := (others => (others => '0'));
    signal lo : natural range 0 to queue_len - 1 := 0;
    signal hi : natural range 0 to queue_len - 1 := 0;
begin
    -- This is essentially just a hardware ring buffer.
    status_calc: process (lo, hi) begin
        if (lo = hi) then
            empty <= '1';
        else
            empty <= '0';
        end if;

        if (((hi + 1) mod queue_len) = lo) then
            full <= '1';
        else
            full <= '0';
        end if;
    end process;

    out_data <= fifo_arr(lo);

    -- 'all' in the sensitivity list is a VHDL-2008 feature that
    -- simply works it out for us. In other words, we're being
    -- lazy, which was anticipated by the IEEE when designing the
    -- language.
    fifo_tick : process (all) begin
        if rising_edge(clk) then
            if rst = '1' then
                fifo_arr <= (others => (others => '0'));
                lo <= 0;
                hi <= 0;
            else
                -- If write is high and we aren't full, write. If read is high and we aren't empty,
                -- read. If both are high, this results in the output window showing the written
                -- value for a single cycle.
                if (in_shift_en = '1') and (full = '0') then
                    fifo_arr(hi) <= in_data;
                    hi <= (hi + 1) mod queue_len;
                elsif (out_shift_en = '1') and (empty = '0') then
                    lo <= (lo + 1) mod queue_len;
                end if;
            end if;
        end if;
    end process;
end architecture;
