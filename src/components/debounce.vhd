--  - Written by z5531794 for the UNSW COMP3211 Design Project, 2026 T2.
library ieee;
use ieee.std_logic_1164.all;

entity debounce is
    generic (
        STABLE_CYCLES : positive := 200000
    );
    port (
        clk : in std_logic;
        rst : in std_logic;
        raw : in std_logic;
        debounced : out std_logic
    );
end debounce;

architecture behavioural of debounce is
    signal counter : natural range 0 to STABLE_CYCLES - 1 := 0;
    signal stable_value : std_logic := '0';
    signal raw_sync : std_logic_vector (1 downto 0) := (others => '0');
begin
    process (clk, rst)
    begin
        if rst = '1' then
            counter <= 0;
            stable_value <= '0';
            raw_sync <= (others => '0');
        elsif rising_edge(clk) then
            raw_sync <= raw_sync(0) & raw;
            if raw_sync(1) /= stable_value then
                if counter = STABLE_CYCLES - 1 then
                    stable_value <= raw_sync(1);
                    counter <= 0;
                else
                    counter <= counter + 1;
                end if;
            else
                counter <= 0;
            end if;
        end if;
    end process;

    debounced <= stable_value;
end architecture;