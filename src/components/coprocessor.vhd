-- Fixed-width vector accelerator for SensorBench.
-- Reads are deliberately split into request and capture states so this unit
-- works with the registered-output board_data_memory BRAM.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;
use work.assignment.all;

entity coprocessor is
    port (
        clk : in std_logic;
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
    type state_t is (
        IDLE,
        CLEAR_STATUS,
        READ_A_REQUEST,
        READ_A_CAPTURE,
        READ_B_REQUEST,
        READ_B_CAPTURE,
        WRITE_BACK,
        ADVANCE,
        WRITE_STATUS
    );
    signal state : state_t := IDLE;
    signal index : natural range 0 to COPROC_VECTOR_LEN - 1 := 0;
    signal latched_op : funct3_t := OP_VADD;
    signal latched_src_a : std_logic_vector (REGISTER_WIDTH - 1 downto 0) := (others => '0');
    signal latched_src_b : std_logic_vector (REGISTER_WIDTH - 1 downto 0) := (others => '0');
    signal latched_dest : std_logic_vector (REGISTER_WIDTH - 1 downto 0) := (others => '0');
    signal element_a : std_logic_vector (7 downto 0) := (others => '0');
    signal element_b : std_logic_vector (7 downto 0) := (others => '0');
    signal result : std_logic_vector (7 downto 0) := (others => '0');
begin
    busy <= '0' when state = IDLE else '1';
    mem_write_en <= '1'
        when state = CLEAR_STATUS or state = WRITE_BACK or state = WRITE_STATUS
        else '0';
    mem_write_data <= result when state = WRITE_BACK
        else X"00" when state = CLEAR_STATUS
        else X"01";

    address_mux: process (all) begin
        case state is
            when READ_A_REQUEST | READ_A_CAPTURE =>
                mem_addr <= std_logic_vector(unsigned(latched_src_a) + index);
            when READ_B_REQUEST | READ_B_CAPTURE =>
                mem_addr <= std_logic_vector(unsigned(latched_src_b) + index);
            when WRITE_BACK =>
                mem_addr <= std_logic_vector(unsigned(latched_dest) + index);
            when CLEAR_STATUS | WRITE_STATUS =>
                mem_addr <= COPROC_STATUS_ADDR;
            when others =>
                mem_addr <= COPROC_STATUS_ADDR;
        end case;
    end process;

    result_mux: process (all)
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

    state_machine: process (clk, rst) begin
        if rst = '1' then
            state <= IDLE;
            index <= 0;
            latched_op <= OP_VADD;
            latched_src_a <= (others => '0');
            latched_src_b <= (others => '0');
            latched_dest <= (others => '0');
            element_a <= (others => '0');
            element_b <= (others => '0');
        elsif rising_edge(clk) then
            assert not (state /= IDLE and en = '1')
                report "Coprocessor received a request while busy"
                severity failure;

            case state is
                when IDLE =>
                    if en = '1' then
                        assert op = OP_VADD or op = OP_VSCALE or op = OP_VCLIP
                            report "Coprocessor received an illegal operation"
                            severity failure;
                        latched_op <= op;
                        latched_src_a <= src_a;
                        latched_src_b <= src_b;
                        latched_dest <= dest;
                        state <= CLEAR_STATUS;
                    end if;
                when CLEAR_STATUS =>
                    index <= 0;
                    state <= READ_A_REQUEST;
                when READ_A_REQUEST =>
                    state <= READ_A_CAPTURE;
                when READ_A_CAPTURE =>
                    element_a <= mem_read_data;
                    if latched_op = OP_VSCALE then
                        element_b <= latched_src_b(7 downto 0);
                        state <= WRITE_BACK;
                    elsif latched_op = OP_VCLIP then
                        state <= WRITE_BACK;
                    else
                        state <= READ_B_REQUEST;
                    end if;
                when READ_B_REQUEST =>
                    state <= READ_B_CAPTURE;
                when READ_B_CAPTURE =>
                    element_b <= mem_read_data;
                    state <= WRITE_BACK;
                when WRITE_BACK =>
                    state <= ADVANCE;
                when ADVANCE =>
                    if index = COPROC_VECTOR_LEN - 1 then
                        state <= WRITE_STATUS;
                    else
                        index <= index + 1;
                        state <= READ_A_REQUEST;
                    end if;
                when WRITE_STATUS =>
                    state <= IDLE;
            end case;
        end if;
    end process;
end architecture;
