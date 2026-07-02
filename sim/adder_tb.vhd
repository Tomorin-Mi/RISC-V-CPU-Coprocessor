LIBRARY ieee;
USE ieee.std_logic_1164.all;

LIBRARY vunit_lib;
CONTEXT vunit_lib.vunit_context;

ENTITY adder_tb IS
	GENERIC (runner_cfg : STRING);
END adder_tb;

ARCHITECTURE behavioural OF adder_tb IS
	COMPONENT adder
		PORT (
			i0, i1 : IN STD_LOGIC;
			ic : IN STD_LOGIC;
			s, co : OUT STD_LOGIC
		);
	END COMPONENT;
	
	FOR adder_0: adder USE ENTITY work.adder;

	SIGNAL i0, i1, ic, s, co : STD_LOGIC;
BEGIN
	adder_0: adder PORT MAP (
		i0 => i0,
		i1 => i1,
		ic => ic,
		s => s,
		co => co
	);

	PROCESS
		TYPE pattern_type IS RECORD
			i0, i1, ic : STD_LOGIC;
			s, co : STD_LOGIC;
		END RECORD;
		
		TYPE pattern_array IS ARRAY (NATURAL RANGE <>) OF pattern_type;

		CONSTANT patterns : pattern_array := (
			('0', '0', '0', '0', '0'),
			('0', '0', '1', '1', '0'),
			('0', '1', '0', '1', '0'),
			('0', '1', '1', '0', '1'),
			('1', '0', '0', '1', '0'),
			('1', '0', '1', '0', '1'),
			('1', '1', '0', '0', '1'),
			('1', '1', '1', '1', '1'));
	BEGIN
		test_runner_setup(runner, runner_cfg);
		
		WHILE test_suite LOOP
			IF run("Check all inputs") THEN
				FOR i IN patterns'range LOOP
					i0 <= patterns(i).i0;
					i1 <= patterns(i).i1;
					ic <= patterns(i).ic;

					wait for 1 ns;
					
					assert s = patterns(i).s
						report "bad sum value" severity error;

					assert co = patterns(i).co
						report "bad carry out value" severity error;
				END LOOP;
			END IF;
		END LOOP;

		test_runner_cleanup(runner);
		wait;
	END PROCESS;
END behavioural;
