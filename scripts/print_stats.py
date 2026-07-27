# Print statistics as extracted from Vivado.
import json
import sys
import math

BASYS3_LUTS = 20800
BASYS3_FFS = 41600

if __name__ == "__main__":

    if len(sys.argv) < 2:
        print("Fatal: Expected at least one argument, got 0.")
        exit(1)

    with open(sys.argv[1], "r") as stat_file:
        try:
            stats = json.loads(stat_file.read())
        except json.JSONDecodeError:
            print("Fatal: JSON file found, but had bad formatting.")
            exit(1)


    if {"wns", "tns", "whs", "ths", "luts", "ffs", "brams"} != set(stats):
        print(f"Fatal: JSON document missing one or more keys. Got {set(stats)}")
        exit(1)

    # Timing figures. Slacks must be positive, and usage figures are printed for posterity.
    found_failed_stat = False

    print("\x1b[1m=== BEGIN TIMING FIGURES ===\x1b[0m")

    for timing_stat in {"wns", "tns", "whs", "ths"}:
        if stats[timing_stat] < 0:
            print(f"  - {timing_stat.upper()}: {stats[timing_stat]} \x1b[1;31m(FAIL)\x1b[0m")
            found_failed_stat = True
        else:
            print(f" - {timing_stat.upper()}: {stats[timing_stat]} \x1b[1;32m(PASS)\x1b[0m")

    print("\x1b[1m=== END TIMING FIGURES ===\x1b[0m")

    # Utilization

    print("\x1b[1m=== BEGIN UTILIZATION FIGURES ===\x1b[0m")

    print(f"""
  - LUTs: {stats["luts"]}/{BASYS3_LUTS} ({math.floor((stats["luts"]/BASYS3_LUTS)*10000)/100}%)
  - FFs: {stats["ffs"]}/{BASYS3_FFS}  ({math.floor((stats["ffs"]/BASYS3_FFS)*10000)/100}%)
  - BRAMs: {stats["brams"]}
""")

    print("\x1b[1m=== END UTILIZATION FIGURES ===\x1b[0m")
