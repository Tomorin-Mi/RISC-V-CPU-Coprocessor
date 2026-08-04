# Marshaller for compiled VHDL programs.
SIM_REF_FILE_LOCATION = "./sim/c/ref.vhd"
SYNTH_REF_FILE_LOCATION = "./src/pkg/assign.vhd"
REQUIRED_KEYS = {"test_token", "program_imem_path"}

SIM_TEST_MAPPINGS = [
    {
        "test_token": "FIB_AS_TEST",
        "program_imem_path": "programs/sim/fib_as/boot.bin"
    },
    {
        "test_token": "FIB_C_TEST",
        "program_imem_path": "programs/sim/fib_c/boot.bin",
        "program_dmem_path": "programs/sim/fib_c/data.bin"
    },
    {
        "test_token": "BENCH_NO_COPROC_TEST",
        "program_imem_path": "programs/synth/bench_no_coproc/boot.bin"
    },
    {
        "test_token": "SENSORBENCH_CPU_TEST",
        "program_imem_path": "programs/synth/sensor_benchmark/sensor_benchmark_cpu.bin"
    },
    {
        "test_token": "SENSORBENCH_COPROC_TEST",
        "program_imem_path": "programs/synth/sensor_benchmark/sensor_benchmark_coproc.bin"
    },
    {
        "test_token": "IMEM_READ_TEST",
        "program_imem_path": "programs/sim/mem_array_c/boot.bin"
    },
    {
        "test_token": "MMIO_TEST",
        "program_imem_path": "programs/sim/mmio_c/boot.bin"
    }
]

SYNTH_MAPPING = {
    "token": "SYNTH_IMEM_INIT",
    "program_imem_path": "programs/synth/sensor_benchmark/sensor_benchmark_coproc.bin"
}

def perform_binary_substitution(target_file_path: str, test_token: str, binary_file_path: str) -> int:
    try:
        binary_file = open(binary_file_path, "rb")
        with binary_file:
            binary_file_bytes = binary_file.read()
    except FileNotFoundError:
        raise ValueError(f"Failed to find imem binary file at 'binary_file_path'. Please ensure that you have compiled/assembled the test programs first.")
    
    with open(target_file_path, "r") as test_reference_package:
        test_ref = test_reference_package.read().split("\n")
    
    # Find the token.
    indices = [i for i, x in enumerate(test_ref) if f"=== BEGIN {test_token} ===" in x]

    if len(indices) < 1:
        print(f"Failed to find the beginning token for '{test_token}'. Skipping.")
        return -1
    elif len(indices) > 1:
        print(f"Warning: Multiple beginning tokens for '{test_token}' found. The first of them, at line {indices[0] + 1}, will be used.")
    
    start_line_idx = indices[0]

    # Count how many spaces pre-ceed the comment token.
    indent = max(test_ref[start_line_idx].find("--"), 0)

    indices = [i for i, x in enumerate(test_ref) if f"=== END {test_token} ===" in x]

    if len(indices) < 1:
        print(f"Failed to find the end token for '{test_token}'. Skipping.")
        return -1
    elif len(indices) > 1:
        print(f"Warning: Multiple end tokens for '{test_token}' found. The first of them, at line {indices[0] + 1}, will be used.")
    
    end_line_idx = indices[0]

    if end_line_idx <= start_line_idx:
        print(f"End token for '{test_token}' was at or before start token. Cannot substitute - skipping.")
        return -1
    
    test_ref = test_ref[0 : start_line_idx + 1] + list(map(lambda x: (' ' * indent) + f"X\"{x:02X}\",", binary_file_bytes)) + [(indent * " " + "X\"00\",\n")*3 + (indent * " " + "X\"00\"")] + test_ref[end_line_idx:]

    with open(target_file_path, "w") as test_reference_package:
        test_reference_package.write("\n".join(test_ref))
    
    return len(binary_file_bytes) + 4


if __name__ == "__main__":
    print("Beginning to marshal simulation only programs into position.")

    for test in SIM_TEST_MAPPINGS:
        if not REQUIRED_KEYS.issubset(set(test)):
            raise ValueError("Test programs must specify at least their substitution token and their instruction memory binary path. Aborting.")
        
        imem_written = perform_binary_substitution(
            SIM_REF_FILE_LOCATION,
            f"{test['test_token']}_IMEM_INIT",
            test["program_imem_path"]
        )
        
        print(f"Wrote {imem_written} bytes into IMEM array of simulation test package.")

        if "program_dmem_path" not in test:
            print(f"Did not find a DMEM file path for test with token '{test['test_token']}'. If this test is an assembly one, then this is expected.")
        else:
            dmem_written = perform_binary_substitution(
                SIM_REF_FILE_LOCATION,
                f"{test['test_token']}_DMEM_INIT",
                test["program_dmem_path"]
            )
            
            print(f"Wrote {dmem_written} bytes into DMEM array of simulation test package.")
    
    print(f"Marshalling the program with name '{SYNTH_MAPPING['token']}' to be synthesized.")

    written = perform_binary_substitution(
        SYNTH_REF_FILE_LOCATION,
        SYNTH_MAPPING['token'],
        SYNTH_MAPPING['program_imem_path']
    )

    print(f"Wrote {written} bytes into IMEM array of synthesis package.")
