-- Utility functions.
--    - Written by z5488646 for the UNSW COMP3211 Design Project, 26T2.
--
-- This is where the endianess flipper and the sign extender functions are housed,
-- avoiding duplicating them in the components that use them; the decode stage and
-- memory stages both use the sign extend function, and both fetch and memory use
-- the endianess swapper when reading memory lines.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package functions is
    function sign_extend(
        src : std_logic_vector;
        dst_width : integer
    ) return std_logic_vector;

    function swap_endianess(
        val : std_logic_vector
    ) return std_logic_vector;
end package;

package body functions is
    function sign_extend(
        src : std_logic_vector;
        dst_width : integer
    ) return std_logic_vector is
        variable extended : std_logic_vector (dst_width - 1 downto 0) := (others => '0');
        -- Avoids an annoying GHDL error regarding the ambiguous direction of src.
        variable source : std_logic_vector (src'length - 1 downto 0) := src;
    begin
        -- Helpfully this will also fail any VUnit tests that run this.
        assert (source'length < dst_width)
            report "sign_extend called with source less than destination"
            severity error;

        if source'length = 1 then
            extended := (others => source(0));
        else
            extended(source'length - 2 downto 0) := source(source'high - 1 downto source'low);

            for i in 0 to extended'length - source'length loop
                extended(extended'length - 1 - i) := source(source'high);
            end loop;
        end if;

        return extended;
    end function;

    function swap_endianess(
        val : std_logic_vector
    ) return std_logic_vector is
        variable val_norm : std_logic_vector (val'length - 1 downto 0) := val;
        variable ret : std_logic_vector(val'length - 1 downto 0);
        constant num_bytes : integer := val'length / 8;
    begin
        assert val'length mod 8 = 0
            report "Endianess swap function recieved an input with a length not a multiple of 8."
            severity error;

        for i in 0 to num_bytes - 1 loop
            ret((num_bytes - i) * 8 - 1 downto (num_bytes - i - 1) * 8) := val_norm(i * 8 + 7 downto i * 8);
        end loop;

        return ret;
    end function;
end package body;