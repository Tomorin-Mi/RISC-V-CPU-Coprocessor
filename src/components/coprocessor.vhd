-- This file implements a vector coprocessor with fucntions VADD / VSCALE / VCLIP
-- on fixed 64 element, 8 bit vectors stored in shared DMEM

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;
use work.assignment.all;

entity coprocessor is
    port (
      clk :  in std_logic;
      rst : in std_logic;

      en : in std_logic;
      op : in funct3_t;
      src_a : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
      src_b : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);
      dest : in std_logic_vector (REGISTER_WIDTH - 1 downto 0);

      mem_addr : out std_logic_vector (REGISTER_WIDTH - 1 downto 0);
      mem_read_data : in std_logic_vector (7 downto 0);
      mem_write_en : out std_logic;
      mem_write_data : out std_logic_vector (7 downto 0);

      busy : out std_logic
    );
end entity;

architecture rtl of coprocessor is
    constant VECTOR_LEN : positive := 64;

    type state_t is (IDLE, READ_A, READ_B, WRITE_BACK, ADVANCE);
    signal state : state_t := IDLE;
    signal index : natural range 0 to VECTOR_LEN - 1 := 0;

    signal latched_op : funct3_t;
    signal latched_src_a : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal latched_src_b : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal latched_dest : std_logic_vector (REGISTER_WIDTH - 1 downto 0);

    signal element_a, element_b, result : std_logic_vector (7 downto 0);
begin
    busy <= '0' when state = IDLE else '1';

    mem_write_en <= '1' when state = WRITE_BACK else '0';
    
    mem_write_data <= result;

    process (state, latched_src_a, latched_src_b, latched_dest, index) begin
        case state is
            when READ_A => mem_addr <= std_logic_vector(unsigned(latched_src_a) + index);
            when READ_B => mem_addr <= std_logic_vector(unsigned(latched_src_b) + index);
            when WRITE_BACK => mem_addr <= std_logic_vector(unsigned(latched_dest) + index);
            when others => mem_addr <= (others => '0');
        end case;
    end process;

    process (latched_op, element_a, element_b)
        variable product : unsigned(15 downto 0);
    begin
        case latched_op is
            when OP_VADD =>
                result <= std_logic_vector(unsigned(element_a) + unsigned(element_b));
            when OP_VSCALE =>
                product := unsigned(element_a) * unsigned(element_b);
                result <= std_logic_vector(product(7 downto 0));
            when OP_VCLIP =>
                if unsigned(element_a) > unsigned(VCLIP_MAX) then
                    result <= VCLIP_MAX;
                else
                    result <= element_a;
                end if;
            when others =>
                result <= (others => '0');
        end case;
    end process;

    operand_dereference: process (state, element_a, element_b, mem_read_data, latched_op, latched_src_b) begin
        -- Operand A gets assigned during READ_B if we're doing a VADD, else during writeback.
        if state = READ_B and latched_op = OP_VADD then
            element_a <= mem_read_data;
        elsif state = WRITE_BACK and latched_op /= OP_VADD then
            element_a <= mem_read_data;
        else
            -- Avoid an annoying warning from Vivado
            element_a <= element_a;
        end if;

        -- Operand B is either a constant or is assigned during WRITEBACK.
        case latched_op is
            when OP_VADD =>
                if state = WRITE_BACK then
                    element_b <= mem_read_data;
                else
                    element_b <= element_b;
                end if;
            
            when OP_VSCALE =>
                element_b <= latched_src_b(7 downto 0);
            
            when OP_VCLIP =>
                element_b <= (others => '0');
            
            when others =>
                element_b <= (others => '0');
        end case;
    end process;

    process (clk, rst) begin
        if rst = '1' then
            state <= IDLE;
            index <= 0;
            latched_src_a <= (others => '0');
            latched_src_b <= (others => '0');
            latched_op <= OP_VADD;
            latched_dest <= (others => '0');
        elsif rising_edge(clk) then
            case state is
                when IDLE =>
                    if en = '1' then
                        latched_op <= op;
                        latched_src_a <= src_a;
                        latched_src_b <= src_b;
                        latched_dest <= dest;
                        index <= 0;
                        state <= READ_A;
                    end if;
                  
                when READ_A =>
                    if latched_op = OP_VSCALE then
                        state <= WRITE_BACK;
                    elsif latched_op = OP_VCLIP then
                        state <= WRITE_BACK;
                    else 
                        state <= READ_B;
                    end if;
                  
                when READ_B =>
                    -- The data line should now have element A on it.
                    state <= WRITE_BACK;
                
                when WRITE_BACK =>
                    -- Both are now latched, compute and write on this cycle.
                    state <= ADVANCE;
                
                when ADVANCE =>
                    if index = VECTOR_LEN - 1 then
                        state <= IDLE;
                    else
                        index <= index + 1;
                        state <= READ_A;
                    end if;
            end case;
        end if;
    end process;
end architecture;
