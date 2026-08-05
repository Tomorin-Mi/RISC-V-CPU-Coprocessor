-- Board data memory test bench.
--   - Written by z5488646 for the UNSW COMP3211 Design Project, 26T2.
--
-- This tests the interleaved data memory that we use for synthesis to the board.
-- They're the same tests as the ordinary load/store tests, albeit the other test
-- benches use a significantly less complex dmem process, as the intention of those
-- tests is testing the instructions themselves.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library vunit_lib;
context vunit_lib.vunit_context;

use work.riscv.all;
use work.implementation.all;

entity board_data_memory_tb is
    generic (
        runner_cfg : string
    );
end entity;

architecture tb of board_data_memory_tb is
    component core 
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

    constant CLOCK_PERIOD : time := 10 ns;

    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal instr_mem_addr : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal instr_mem_data : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal instr_mem_valid : std_logic;
    signal data_mem_addr : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal data_mem_data : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal data_mem_valid : std_logic;
    signal data_mem_write_en : std_logic;
    signal data_mem_write_data : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal data_mem_write_width : natural range 1 to 4;

    signal sw : std_logic_vector (15 downto 0) := (others => '0');
    signal led : std_logic_vector (15 downto 0);
    signal display_register : std_logic_vector (15 downto 0);

    -- Units of instructions
    constant INSTR_MEMORY_SIZE : natural := 64;
    -- Units of bytes
    constant DATA_MEMORY_SIZE : natural := 256;

    type imem_array_t is array (0 to INSTR_MEMORY_SIZE - 1) of std_logic_vector(31 downto 0);
    signal instr_mem_array : imem_array_t;

    signal reg_file_spy : regfile_arr_t;
begin
    clock_proc: process begin
        loop
            wait for CLOCK_PERIOD / 2;
            clk <= not clk;
        end loop;
    end process;

    reg_file_spy <= << signal .board_data_memory_tb.uut.register_file_inst.regfile_arr : regfile_arr_t >>;

    imem_proc: process (instr_mem_addr, instr_mem_array)
        variable valid : std_logic := '0';
        variable instruction_be : std_logic_vector(INSTRUCTION_WIDTH - 1 downto 0);
    begin
        valid := '1' when (0 <= unsigned(instr_mem_addr(REGISTER_WIDTH - 2 downto 2)) and unsigned(instr_mem_addr(REGISTER_WIDTH - 2 downto 2)) <= 63) else '0';
        -- imem_data <= emu_mem.get_memory((others => '0'));
        instr_mem_valid <= valid;

        if ?? valid then
            instruction_be := instr_mem_array(to_integer(unsigned(instr_mem_addr(REGISTER_WIDTH - 2 downto 2))));

            -- Swap endianess manually. We won't use the function to do this to avoid it simply testing that the endianess swapper is an involution
            -- as opposed to actually checking if the processor is reading LE correctly.
            instr_mem_data(31 downto 24) <= instruction_be(7 downto 0);
            instr_mem_data(23 downto 16) <= instruction_be(15 downto 8);
            instr_mem_data(15 downto 8)  <= instruction_be(23 downto 16);
            instr_mem_data(7 downto 0)   <= instruction_be(31 downto 24);
        else
            instr_mem_data <= (others => '0');
        end if;
    end process;

    -- Technically this isn't the UUT here, but it's the one that drives the test stimulus,
    -- so it stays.
    uut: core port map (
        clk => clk,
        rst => rst,
        instr_mem_addr => instr_mem_addr,
        instr_mem_data => instr_mem_data,
        instr_mem_valid => instr_mem_valid,
        data_mem_addr => data_mem_addr,
        data_mem_data => data_mem_data,
        data_mem_valid => data_mem_valid,
        data_mem_write_en => data_mem_write_en,
        data_mem_write_data => data_mem_write_data,
        data_mem_write_width => data_mem_write_width,
        sw => sw,
        led => led,
        display_register => display_register,
        uart_rx => '1',
        uart_tx => open
    );

    board_data_memory_inst: board_data_memory generic map (
        memory_size => DATA_MEMORY_SIZE
    ) port map (
        clk => clk,
        addr => data_mem_addr,
        read_data => data_mem_data,
        read_data_valid => data_mem_valid,
        write_data => data_mem_write_data,
        write_en => data_mem_write_en,
        write_width => data_mem_write_width
    );


    main: process begin
        test_runner_setup(runner, runner_cfg);

        while test_suite loop
            if run("Loads and stores work with board DMEM") then
                -- Some light (and hazardous) loads and stores. This tests
                -- if loading and storing works, and if the hazards created
                -- by doing so work as well. It does not use LUI or AUIPC for
                -- building memory addresses - it is assumed these are not yet
                -- implemented.
                instr_mem_array <= (
                    "00010010001100000000000010010011",  -- $x1 <- 0x123
                    "00000000110000001001000010010011",  -- $x1 <- $x1 << 12
                    "01000101011000001110000010010011",  -- $x1 <- $x1 | 0x456
                    "00000000100000001001000010010011",  -- $x1 <- $x1 << 8
                    "00000111100000001110000010010011",  -- $x1 <- $x1 | 0x78
                    "11111111101100000000000100010011",  -- $x2 <- -5
                    "00000000111100000000000110010011",  -- $x3 <- 0xF
                    "00000001110000011001000110010011",  -- $x3 <- $x3 << 28
                    "00000000000100011010000000100011", -- M[$x3 + 0] <- $x1
                    "00000000000100011001001000100011", -- M[$x3 + 4] <- $x1[15:0]
                    "00000000000100011000010000100011", -- M[$x3 + 8] <- $x1[7:0]
                    "00000000001000011010011000100011", -- M[$x3 + 12] <- $x2
                    "00000000001000011001100000100011", -- M[$x3 + 16] <- $x2[15:0]
                    "00000000001000011000101000100011", -- M[$x3 + 20] <- $x2[7:0]
                    "00000000000000011010001000000011", -- $x4 <- M[$x3 + 3 : $x3 + 0]
                    "00000000010000011001001010000011", -- $x5 <- M[$x3 + 5 : $x3 + 4]
                    "00000000100000011000001100000011", -- $x6 <- M[$x3 + 8 : $x3 + 8]
                    "00000000010000011101001110000011", -- $x7 <- M[$x3 + 5 : $x3 + 4] (unsigned)
                    "00000000100000011100010000000011", -- $x8 <- M[$x3 + 8 : $x3 + 8] (unsigned)
                    "00000000110000011010010010000011", -- $x9 <- M[$x3 + 3 : $x3 + 12]
                    "00000001000000011001010100000011", -- $x10 <- M[$x3 + 5 : $x3 + 16]
                    "00000001010000011000010110000011", -- $x11 <- M[$x3 + 8 : $x3 + 20]
                    "00000001000000011101011000000011", -- $x12 <- M[$x3 + 5 : $x3 + 16] (unsigned)
                    "00000001010000011100011010000011", -- $x13 <- M[$x3 + 8 : $x3 + 20] (unsigned)
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait until (?? << signal .board_data_memory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_en) and << signal .board_data_memory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_addr = 0 for CLOCK_PERIOD * 64;

                wait until falling_edge(clk);

                -- The syntax for hexadecimal integer literals in VHDL is amusingly terrible.
                check_equal(
                    unsigned(reg_file_spy(1)),
                    16#1234_5678#,
                    "Register mismatch for x1 (setup)"
                );

                check_equal(
                    signed(reg_file_spy(2)),
                    -5,
                    "Register mismatch for x2 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(3)),
                    unsigned'(X"F0000000"),
                    "Register mismatch for x3 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(4)),
                    unsigned'(X"12345678"),
                    "Register mismatch for x4 (store/load word)"
                );

                check_equal(
                    unsigned(reg_file_spy(5)),
                    unsigned'(X"00005678"),
                    "Register mismatch for x5 (store/load half-word)"
                );

                check_equal(
                    unsigned(reg_file_spy(6)),
                    unsigned'(X"00000078"),
                    "Register mismatch for x6 (store/load byte)"
                );

                check_equal(
                    unsigned(reg_file_spy(7)),
                    unsigned'(X"00005678"),
                    "Register mismatch for x7 (store/load half-word, zero-extended)"
                );

                check_equal(
                    unsigned(reg_file_spy(8)),
                    unsigned'(X"00000078"),
                    "Register mismatch for x8 (store/load byte, zero-extended)"
                );

                check_equal(
                    signed(reg_file_spy(9)),
                    -5,
                    "Register mismatch for x9 (store/load word, negative value)"
                );

                check_equal(
                    signed(reg_file_spy(10)),
                    -5,
                    "Register mismatch for x10 (store/load half-word, negative value)"
                );

                check_equal(
                    signed(reg_file_spy(11)),
                    -5,
                    "Register mismatch for x11 (store/load byte, negative value)"
                );

                check_equal(
                    unsigned(reg_file_spy(12)),
                    unsigned'(X"0000FFFB"),
                    "Register mismatch for x12 (store/load half-word, negative value, zero-extended)"
                );

                check_equal(
                    unsigned(reg_file_spy(13)),
                    unsigned'(X"000000FB"),
                    "Register mismatch for x13 (store/load byte, negative value, zero-extended)"
                );
            end if;

            if run("Board Data Memory is correctly little-endian") then
                -- Check that memory is LE. Technically RISC-V does not
                -- define an endianess, but all C compilers assume that
                -- it is LE, and don't work for some edge cases if
                -- configured for BE.
                instr_mem_array <= (
                    "00010010001100000000000010010011", -- $x1 <- 0x123
                    "00000000110000001001000010010011", -- $x1 <- $x1 << 12
                    "01000101011000001110000010010011", -- $x1 <- $x1 | 0x456
                    "00000000100000001001000010010011", -- $x1 <- $x1 << 8
                    "00000111100000001110000010010011", -- $x1 <- $x1 | 0x78
                    "00000000111100000000000100010011", -- $x2 <- 0xF
                    "00000001110000010001000100010011", -- $x2 <- $x2 << 28
                    "00000000000100010010000000100011", -- M[$x2 + 0] <- $x1
                    "00000000000100010001001000100011", -- M[$x2 + 4] <- $x1[15:0]
                    "00000000000000010000000110000011", -- $x3 <- M[$x2]
                    "00000000010000010000001000000011", -- $x4 <- M[$x2 + 4]
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait until (?? << signal .board_data_memory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_en) and << signal .board_data_memory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_addr = 0 for CLOCK_PERIOD * 32;
                wait until falling_edge(clk);

                -- The syntax for hexadecimal integer literals in VHDL is amusingly terrible.
                check_equal(
                    unsigned(reg_file_spy(1)),
                    16#1234_5678#,
                    "Register mismatch for x1 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(2)),
                    unsigned'(X"F0000000"),
                    "Register mismatch for x2 (setup)"
                );

                check_false(
                    unsigned(reg_file_spy(3)) = X"00000012",
                    "Register mismatch for x3. System is big-endian."
                );

                check_equal(
                    unsigned(reg_file_spy(3)),
                    unsigned'(X"00000078"),
                    "Register mismatch for x3 (unexpected value)"
                );

                check_false(
                    unsigned(reg_file_spy(4)) = X"00000056",
                    "Register mismatch for x4. System is big-endian."
                );

                check_equal(
                    unsigned(reg_file_spy(4)),
                    unsigned'(X"00000078"),
                    "Register mismatch for x4 (unexpected value)"
                );
            end if;

            if run("Board data memory does not overwrite incorrect section of bank - half words") then
                instr_mem_array <= (
                    "00010010001100000000000010010011",  -- $x1 <- 0x123
                    "00000000110000001001000010010011",  -- $x1 <- $x1 << 12
                    "01000101011000001110000010010011",  -- $x1 <- $x1 | 0x456
                    "00000000100000001001000010010011",  -- $x1 <- $x1 << 8
                    "00000111100000001110000010010011",  -- $x1 <- $x1 | 0x78
                    "11111111101100000000000100010011",  -- $x2 <- -5
                    "00000000111100000000000110010011",  -- $x3 <- 0xF
                    "00000001110000011001000110010011",  -- $x3 <- $x3 << 28
                    "00000000000100011010000000100011", -- M[$x3 + 0] <- $x1
                    "00000000000100011001000000100011", -- M[$x3 + 0] <- $x1[15:0]
                    "00000000000000011010001000000011", -- $x4 <- M[$x3 + 3 : $x3 + 0]
                    "00000000000100011001000100100011", -- M[$x3 + 2] <- $x1[15:0]
                    "00000000000000011010001010000011", -- $x5 <- M[$x3 + 3 : $x3 + 0]
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait until (?? << signal .board_data_memory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_en) and << signal .board_data_memory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_addr = 0 for CLOCK_PERIOD * 64;

                wait until falling_edge(clk);

                -- The syntax for hexadecimal integer literals in VHDL is amusingly terrible.
                check_equal(
                    unsigned(reg_file_spy(1)),
                    16#1234_5678#,
                    "Register mismatch for x1 (setup)"
                );

                check_equal(
                    signed(reg_file_spy(2)),
                    -5,
                    "Register mismatch for x2 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(3)),
                    unsigned'(X"F0000000"),
                    "Register mismatch for x3 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(4)),
                    unsigned'(X"12345678"),
                    "Register mismatch for x4 (store half clobbered store word)"
                );

                check_equal(
                    unsigned(reg_file_spy(5)),
                    unsigned'(X"56785678"),
                    "Register mismatch for x5 (offset half word store)"
                );
            end if;

            if run("Board data memory does not overwrite incorrect section of bank - bytes") then
                instr_mem_array <= (
                    "00010010001100000000000010010011",  -- $x1 <- 0x123
                    "00000000110000001001000010010011",  -- $x1 <- $x1 << 12
                    "01000101011000001110000010010011",  -- $x1 <- $x1 | 0x456
                    "00000000100000001001000010010011",  -- $x1 <- $x1 << 8
                    "00000111100000001110000010010011",  -- $x1 <- $x1 | 0x78
                    "11111111101100000000000100010011",  -- $x2 <- -5
                    "00000000111100000000000110010011",  -- $x3 <- 0xF
                    "00000001110000011001000110010011",  -- $x3 <- $x3 << 28
                    "00000000000100011010000000100011", -- M[$x3 + 0] <- $x1
                    "00000000000100011000000000100011", -- M[$x3 + 0] <- $x1[7:0]
                    "00000000000000011010001000000011", -- $x4 <- M[$x3 + 3 : $x3 + 0]
                    "00000000000100011000000100100011", -- M[$x3 + 2] <- $x1[7:0]
                    "00000000000000011010001010000011", -- $x5 <- M[$x3 + 3 : $x3 + 0]
                    "00000000000100011000010000010011", -- $x8 <- $x3 + 1
                    "00000000000101000000000000100011", -- M[$x8 + 0] <- $x1[7:0]
                    "00000000000000011010001100000011", -- $x6 <- M[$x3 + 3 : $x3 + 0]
                    "00000000001001000000010000010011", -- $x8 <- $x8 + 2
                    "00000000000101000000000000100011", -- M[$x8 + 0] <- $x1[7:0]
                    "00000000000000011010001110000011", -- $x7 <- M[$x3 + 3 : $x3 + 0]
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait until (?? << signal .board_data_memory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_en) and << signal .board_data_memory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_addr = 0 for CLOCK_PERIOD * 64;

                wait until falling_edge(clk);

                -- The syntax for hexadecimal integer literals in VHDL is amusingly terrible.
                check_equal(
                    unsigned(reg_file_spy(1)),
                    16#1234_5678#,
                    "Register mismatch for x1 (setup)"
                );

                check_equal(
                    signed(reg_file_spy(2)),
                    -5,
                    "Register mismatch for x2 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(3)),
                    unsigned'(X"F0000000"),
                    "Register mismatch for x3 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(8)),
                    unsigned'(X"F0000003"),
                    "Register mismatch for x8 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(4)),
                    unsigned'(X"12345678"),
                    "Register mismatch for x4 (store byte clobbered store word)"
                );

                check_equal(
                    unsigned(reg_file_spy(5)),
                    unsigned'(X"12785678"),
                    "Register mismatch for x5 (offset store byte)"
                );

                check_equal(
                    unsigned(reg_file_spy(6)),
                    unsigned'(X"12787878"),
                    "Register mismatch for x6 (offset store byte)"
                );

                check_equal(
                    unsigned(reg_file_spy(7)),
                    unsigned'(X"78787878"),
                    "Register mismatch for x7 (offset store byte)"
                );
            end if;

            if run("Board data memory handles sequenced byte reads") then
                instr_mem_array <= (
                    "00010010001100000000000010010011",  -- $x1 <- 0x123
                    "00000000110000001001000010010011",  -- $x1 <- $x1 << 12
                    "01000101011000001110000010010011",  -- $x1 <- $x1 | 0x456
                    "00000000100000001001000010010011",  -- $x1 <- $x1 << 8
                    "00000111100000001110000010010011",  -- $x1 <- $x1 | 0x78
                    "11111111101100000000000100010011",  -- $x2 <- -5
                    "00000000111100000000000110010011",  -- $x3 <- 0xF
                    "00000001110000011001000110010011",  -- $x3 <- $x3 << 28
                    "00000000000100011010000000100011", -- M[$x3 + 0] <- $x1
                    "00000000000000011010001000000011", -- $x4 <- M[$x3 + 3 : $x3 + 0]
                    "00000000000000011000001010000011", -- $x5 <- M[$x3]
                    "00000000000100011000010000010011", -- $x8 <- $x3 + 1
                    "00000000000001000000001100000011", -- $x6 <- M[$x8]
                    "00000000000101000000010000010011", -- $x8 <- $x8 + 1
                    "00000000000001000000001110000011", -- $x7 <- M[$x8]
                    "00000000000101000000010000010011", -- $x8 <- $x8 + 1
                    "00000000000001000000010010000011", -- $x9 <- M[$x8]
                    others => "00000000000000000000000000010011"
                );

                wait for 1 ps;

                rst <= '1';
                wait for CLOCK_PERIOD * 3;
                wait until falling_edge(clk);

                rst <= '0';

                wait until (?? << signal .board_data_memory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_en) and << signal .board_data_memory_tb.uut.mem_wb_reg : mem_wb_reg_t >>.register_write_addr = 0 for CLOCK_PERIOD * 64;

                wait until falling_edge(clk);

                -- The syntax for hexadecimal integer literals in VHDL is amusingly terrible.
                check_equal(
                    unsigned(reg_file_spy(1)),
                    16#1234_5678#,
                    "Register mismatch for x1 (setup)"
                );

                check_equal(
                    signed(reg_file_spy(2)),
                    -5,
                    "Register mismatch for x2 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(3)),
                    unsigned'(X"F0000000"),
                    "Register mismatch for x3 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(8)),
                    unsigned'(X"F0000003"),
                    "Register mismatch for x8 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(4)),
                    unsigned'(X"12345678"),
                    "Register mismatch for x4 (setup)"
                );

                check_equal(
                    unsigned(reg_file_spy(5)),
                    unsigned'(X"00000078"),
                    "Register mismatch for x5 (load byte)"
                );

                check_equal(
                    unsigned(reg_file_spy(6)),
                    unsigned'(X"00000056"),
                    "Register mismatch for x6 (load byte)"
                );

                check_equal(
                    unsigned(reg_file_spy(7)),
                    unsigned'(X"00000034"),
                    "Register mismatch for x7 (load byte)"
                );

                check_equal(
                    unsigned(reg_file_spy(9)),
                    unsigned'(X"00000012"),
                    "Register mismatch for x9 (load byte)"
                );
            end if;
        end loop;

        test_runner_cleanup(runner);
    end process;
end architecture;
