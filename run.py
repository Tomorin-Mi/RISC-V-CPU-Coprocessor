from vunit import VUnit

vu = VUnit.from_argv(compile_builtins=False)

vu.add_vhdl_builtins()
# vu.set_compile_option("ghdl.a_flags", ["-g"])

lib = vu.add_library("lib")
lib.add_source_files("src/**/*.vhd")
lib.add_source_files("sim/**/*.vhd")

# vu.set_sim_option("ghdl.sim_flags", ["--backtrace-severity=warning"])

vu.main()
