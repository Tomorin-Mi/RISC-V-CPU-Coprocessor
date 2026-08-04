-- Register file.
--  - Written by z5488646 for the UNSW COMP3211 Design Project, 2026 T2.

library ieee;
use ieee.std_logic_1164.all;

use work.riscv.all;
use work.implementation.all;

entity register_file is
    port (
        clk                 : in  std_logic;
        rst                 : in  std_logic;
        register_a_addr     : in  natural range 0 to (X_REG_COUNT - 1);
        register_b_addr     : in  natural range 0 to (X_REG_COUNT - 1);
        register_write_addr : in  natural range 0 to (X_REG_COUNT - 1);
        register_write_en   : in  std_logic;
        register_write_data : in  std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        register_a_data     : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
        register_b_data     : out std_logic_vector (REGISTER_WIDTH - 1 downto 0)
    );
end entity;

architecture rtl of register_file is
    attribute DONT_TOUCH : boolean;
    
    signal regfile_arr : regfile_arr_t := (others => (others => '0'));
    attribute DONT_TOUCH of regfile_arr : signal is true;
begin
    reg_writes: process (clk, rst, register_write_addr, register_write_en) begin
        if rst = '1' then
            regfile_arr <= (others => (others => '0'));
        elsif rising_edge(clk) and (?? register_write_en) and register_write_addr /= 0 then
            regfile_arr(register_write_addr) <= register_write_data;
        end if;
    end process;

    -- Avoids hazards from the use of the rising edge (rather than the falling one)
    -- above.
    register_a_short_circuit: process (register_a_addr, register_write_addr, register_write_en, register_write_data, regfile_arr) begin
        if (?? register_write_en) and register_a_addr = register_write_addr and register_a_addr /= 0 then
            register_a_data <= register_write_data;
        else
            register_a_data <= regfile_arr(register_a_addr);
        end if;
    end process;

    register_b_short_circuit: process (register_b_addr, register_write_addr, register_write_en, register_write_data, regfile_arr) begin
        if (?? register_write_en) and register_b_addr = register_write_addr and register_b_addr /= 0 then
            register_b_data <= register_write_data;
        else
            register_b_data <= regfile_arr(register_b_addr);
        end if;
    end process;
end architecture;