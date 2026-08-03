#!/usr/bin/env python3
"""Convert the board SensorBenchmark binary into a synthesizable VHDL package."""

from argparse import ArgumentParser
from pathlib import Path


def render_package(program: bytes) -> str:
    entries = ",\n".join(
        f'        {index} => X"{value:02X}"'
        for index, value in enumerate(program)
    )

    return f"""-- SensorBenchmark program image used by the Basys3 program ROM.
-- Regenerate with programs/generate_program_rom.py after rebuilding the binary.

library ieee;
use ieee.std_logic_1164.all;

package sensor_benchmark_program is
    type program_byte_array_t is array (natural range <>) of
        std_logic_vector(7 downto 0);

    constant SENSOR_BENCHMARK_IMAGE : program_byte_array_t := (
{entries}
    );
end package;
"""


def main() -> None:
    parser = ArgumentParser()
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()

    program = args.input.read_bytes()
    if not program:
        raise ValueError(f"Program binary is empty: {args.input}")

    rendered = render_package(program)
    existing = args.output.read_text() if args.output.exists() else None
    if rendered != existing:
        args.output.write_text(rendered)

    print(f"Wrote {len(program)} program bytes to {args.output}")


if __name__ == "__main__":
    main()
