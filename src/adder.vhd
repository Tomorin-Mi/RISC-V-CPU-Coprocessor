-- This is not part of the design project. It is here to demonstrate, and confirm the functionality of,
-- the unit tests and any other associated infrastructure.

LIBRARY ieee;
USE ieee.std_logic_1164.all;

ENTITY adder IS
	PORT (
		i0, i1 : IN STD_LOGIC;
		ic : IN STD_LOGIC;
		s, co : OUT STD_LOGIC
	);
END adder;

ARCHITECTURE rtl OF adder IS
BEGIN
	s <= i0 xor i1 xor ic;
	co <= (i0 and i1) or (i0 and ic) or (i1 and ic);
END rtl;