library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

use work.riscv.all;
use work.implementation.all;
use work.assignment.all;

library vunit_lib;
context vunit_lib.vunit_context;

entity coprocessor_tb is
    generic (runner_cfg : string);
end entity;

architecture tb of coprocessor_tb is
    constant CLOCK_PERIOD : time := 10 ns;
    constant ELEM_W : natural := 8;
    constant VEC_LEN : natural := 64;

    subtype byte_type is std_logic_vector (ELEM_W - 1 downto 0);


    constant MEM_SIZE : natural := 8192;
    constant STATUS_OFF : natural := 16#FFF#;
    constant OFF_B : natural := 128;
    constant OFF_C : natural := 512;
    constant OFF_A : natural := 1024;

    type memory_type is protected
        procedure fill (value : byte_type);
        procedure store (offset : natural; value : byte_type);
        impure function load (offset : natural ) return byte_type;
    end protected;

    type memory_type is protected body
        type arr_t is array (0 to MEM_SIZE - 1) of byte_type;
        variable cells : arr_t := (others =>(others => 'X')); --uninitialised memory

        --fill all cells with a certain value
        procedure fill (value : byte_type) is           
        begin
            cells := (others => value);
        end procedure;

        procedure store (offset : natural; value : byte_type) is
        begin 
            cells(offset) := value;
        end procedure;

        --impure because accessing cells which is outside of function
        impure function load (offset : natural) return byte_type is
        begin
            return cells(offset);
        end function;
    end protected body;

    shared variable mem : memory_type;

    --cprocessor wires and signals
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';

    signal en : std_logic := '0';
    signal op : funct3_t := (others => '0');
    signal src_a : std_logic_vector (REGISTER_WIDTH - 1 downto 0) := (others => '0');
    signal src_b : std_logic_vector (REGISTER_WIDTH - 1 downto 0) := (others => '0');
    signal dest : std_logic_vector (REGISTER_WIDTH - 1 downto 0) := (others => '0');
    signal busy : std_logic;

    --mem stuff
    signal mem_addr : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
    signal mem_read_data : byte_type;
    signal mem_write_data: byte_type;
    signal mem_write_en : std_logic;
    type byte_vec_t is array (natural range <>) of natural range 0 to 255;

    
    function abs_addr (offset : natural) return std_logic_vector is
    begin
        return std_logic_vector(unsigned(MEMORY_START) + offset);
    end function;

    -- Rrturns offset of addr
    function offset_of (addr : std_logic_vector) return integer is
        variable delta : unsigned (REGISTER_WIDTH - 1 downto 0);
    begin
        delta := unsigned(addr) - unsigned(MEMORY_START);
        -- checking if outside of memory
        if delta < MEM_SIZE then
            return to_integer(delta);
        else
            return -1;
        end if;
    end function;
begin
    clk <= not clk after CLOCK_PERIOD / 2;

    dut: entity work.coprocessor
        port map (
            clk => clk,
            rst => rst,
            en => en,
            op => op,
            src_a => src_a,
            src_b => src_b,
            dest => dest,
            mem_addr => mem_addr,
            mem_read_data => mem_read_data,
            mem_write_en => mem_write_en,
            mem_write_data => mem_write_data,
            busy => busy
        );

    --DMEM
    memory: process (clk, mem_addr)
        variable offset : integer;
    begin
        offset := offset_of(mem_addr);
        if mem_write_en = '1'  and rising_edge(clk) then 
            if offset >= 0 then
                mem.store(offset, mem_write_data);
            else
                report "Writing outside of memory" severity error;
            end if;
        end if;

        if rising_edge(clk) then
            if offset >= 0 then  
                mem_read_data <= mem.load(offset);
            else
                mem_read_data <= (others => '0');
            end if;    
        end if;
    end process;

    main: process
        variable expected : byte_vec_t (0 to VEC_LEN - 1);

        -- reset before testing
        procedure reset_dut is
        begin
            rst <= '1';
            wait until rising_edge(clk);
            rst <= '0';
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;

        -- stores value into dmem
        procedure mem_store (offset : natural; value : natural) is
        begin
            mem.store(offset, std_logic_vector(to_unsigned(value, ELEM_W)));
        end procedure;

        procedure fill_vector (offset : natural; value : natural) is
        begin
            for i in 0 to VEC_LEN - 1 loop
                mem_store(offset + i, value);
            end loop;
        end procedure;

        -- dipatches + wait
        procedure issue (
            operation : funct3_t;
            src_off : natural;
            -- this is so we can accpet a number for scaling or b register address
            b : std_logic_vector (REGISTER_WIDTH - 1 downto 0);
            dst_off : natural
        ) is
            variable cycles : natural := 0;
        begin
            op <= operation;
            src_a <= abs_addr(src_off);
            src_b <= b;
            dest <= abs_addr(dst_off);
            en <= '1';

            wait until rising_edge(clk);
            en <= '0';

            -- Make sure variables are uninitialised
            op <= (others => '-');
            src_a <= (others => '-');
            src_b <= (others => '-');
            dest <= (others => '-');

            wait for 1 ns;
            check(busy = '1', "busy did not assert after the enable pulse");


            while busy = '1' loop
                wait until rising_edge(clk);
                cycles := cycles + 1;
                wait for 1 ns;

                if cycles = 1 then
                    check_equal(
                        to_integer(unsigned(mem.load(STATUS_OFF))),
                        0,
                        "status was not cleared"
                    );
                end if;
            end loop;

            check_equal(
                to_integer(unsigned(mem.load(STATUS_OFF))),
                1,
                "status was not set after completion"
            );

            if operation = OP_VADD then
                check_equal(cycles,386,"VADD cycle count mismatch");
            else
                check_equal(cycles,258,"coprocessor cycle count mismatch");
            end if;

            report "coprocessor cycles = " & integer'image(cycles) severity note;
        end procedure;

        --checks if values are placed correctly
        procedure check_vector (offset : natural; values : byte_vec_t; tag : string) is
        begin
            for i in values'range loop
                check_equal(to_integer(unsigned(mem.load(offset + i))), values(i),
                    tag & ": element " & to_string(i) & " mismatch");
            end loop;
        end procedure;
    begin
        test_runner_setup(runner, runner_cfg);

        while test_suite loop
            mem.fill((others => 'U'));
            reset_dut;

            --Vector adding tests
            if run("vadd_basic") then
                for i in 0 to VEC_LEN - 1 loop
                    mem_store(OFF_B + i, i + 1); -- grabbing each element in vector
                    mem_store(OFF_C + i, VEC_LEN - i);
                    expected(i) := 65;
                end loop;

                issue(OP_VADD, OFF_B, abs_addr(OFF_C), OFF_A);
                check_vector(OFF_A, expected, "vadd_basic");
            end if;

            if run("vadd_zero") then
                for i in 0 to VEC_LEN - 1 loop
                    mem_store(OFF_B + i, i);
                    expected(i) := i;
                end loop;
                fill_vector(OFF_C, 0);

                issue(OP_VADD, OFF_B, abs_addr(OFF_C), OFF_A);
                check_vector(OFF_A, expected, "vadd_zero_zero");
            end if;

            if run("vadd_same") then
                --B and C are the same
                for i in 0 to VEC_LEN - 1 loop
                    mem_store(OFF_B + i, i);
                    expected(i) := 2*i;
                end loop;

                issue(OP_VADD, OFF_B, abs_addr(OFF_B), OFF_A);
                check_vector(OFF_A, expected, "vadd_same");
            end if;

            if run("vadd_wrap") then
                fill_vector(OFF_B, 200);
                fill_vector(OFF_C, 100);
                for i in 0 to VEC_LEN - 1 loop
                    expected(i) := 44;
                end loop;

                issue(OP_VADD, OFF_B, abs_addr(OFF_C), OFF_A);
                check_vector(OFF_A, expected, "vadd_wrap");
            end if;

            --Vector scaling tests
            if run("vscale_by_zero") then
                fill_vector(OFF_B, 16#7F#);
                for i in 0 to VEC_LEN - 1 loop
                    expected(i) := 0;
                end loop;

                issue(OP_VSCALE, OFF_B, X"00000000", OFF_A);
                check_vector(OFF_A, expected, "vscale_by_zero");
            end if;

            if run("vscale_by_one") then
                -- nothing should change
                for i in 0 to VEC_LEN - 1 loop
                    mem_store(OFF_B + i, (3*i));
                    expected(i) := 3*i;
                end loop;
                issue(OP_VSCALE, OFF_B, X"00000001", OFF_A);
                check_vector(OFF_A, expected, "vscale_by_one");
            end if;

            if run("vscale_by_two") then
                for i in 0 to VEC_LEN - 1 loop
                    mem_store(OFF_B + i, i);
                    expected(i) := (i * 2) mod 256;
                end loop;
                issue(OP_VSCALE, OFF_B, X"00000002", OFF_A);
                check_vector(OFF_A, expected, "vscale_by_two");
            end if;

            if run("vscale_wrap") then
                fill_vector(OFF_B, 200);
                for i in 0 to VEC_LEN - 1 loop
                    expected(i) := 144;
                end loop;

                issue(OP_VSCALE, OFF_B, X"00000002", OFF_A);
                check_vector(OFF_A, expected, "vscale_wrap");
            end if;

            if run("vscale_element_independence") then
                -- cehcks other element A does not change
                fill_vector(OFF_B, 0);
                mem_store(OFF_B + 31, 2);
                for i in 0 to VEC_LEN - 1 loop
                    expected(i) := 0;
                end loop;
                expected(31) := 8;

                issue(OP_VSCALE, OFF_B, X"00000004", OFF_A);
                check_vector(OFF_A, expected, "vscale_element_independence");
            end if;

            -- vector clipping tests
            if run("vclip_overflow") then
                for i in 0 to VEC_LEN - 1 loop
                    mem_store(OFF_B + i, 64 + i);
                    expected(i) := 64;
                end loop;

                issue(OP_VCLIP, OFF_B, X"00000000", OFF_A);
                check_vector(OFF_A, expected, "vclip_overflow");
            end if;

            if run("vclip_no_clip") then
                for i in 0 to VEC_LEN - 1 loop
                    mem_store(OFF_B + i, i+ 1);
                    expected(i) := (i + 1);
                end loop;  

                issue(OP_VCLIP, OFF_B, X"00000000", OFF_A);
                check_vector(OFF_A, expected, "vclip_no_clip");
            end if;

            if run("reset_aborts_in_flight") then
                fill_vector(OFF_B, 10);
                fill_vector(OFF_C, 20);

                op <= OP_VADD;
                src_a <= abs_addr(OFF_B);
                src_b <= abs_addr(OFF_C);
                dest <= abs_addr(OFF_A);
                en <= '1';

                wait until rising_edge(clk);
                en <= '0';
                wait for 1 ns;
                check(busy = '1', "busy did not assert");

                for i in 0 to 7 loop
                    wait until rising_edge(clk);
                end loop;

                rst <= '1';
                wait for 1 ns;
                check(busy = '0', "reset did not abort the operation");
                check_equal(
                    to_integer(unsigned(mem.load(STATUS_OFF))),
                    0,
                    "aborted operation incorrectly completed"
                );

                rst <= '0';
                wait until rising_edge(clk);
                wait for 1 ns;
            end if;

        end loop;

        test_runner_cleanup(runner);
    end process;

    test_runner_watchdog(runner, 100 us);
end architecture;
