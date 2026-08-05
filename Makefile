# Large makefile.
PYTHON := $(shell command -v python3 2> /dev/null || command -v python 2> /dev/null)
PIP := $(shell command -v pip3 2> /dev/null || command -v pip 2> /dev/null)
CORECOUNT := $(shell nproc 2>/dev/null || getconf _NPROCESSORS_ONLN)
# GHDL C-program tests each allocate a large simulated DMEM and emit a GHW
# waveform. Running one worker per reported container CPU can exhaust Docker's
# memory and kill a random simulation with an empty output file.
TEST_JOBS ?= 4
DESIGN_SRCS := $(shell find src -type f -name *.vhd)
CONSTR_SRCS := $(shell find constr -type f -name *.xdc)
PROJECT_DIR := ./vivado
PROJECT_NAME := 3211_design_project
PROJECT_TOP_LEVEL_ENTITY := board

.PHONY: help test verify eject build clean synth impl stats bitstream validate_vivado_presence

help:
	@echo "COMP3211 Design Project Build System. Written by z5488646, 2026."
	@echo "Command List:"
	@echo "    help"
	@echo "        Shows this message."
	@echo "    test"
	@echo "        Runs unit tests with waveform outputs enabled."
	@echo "    verify"
	@echo "        Runs formal verification tests."
	@echo "    eject"
	@echo "        Generates a Vivado .xpr file that can be used to open the project in Vivado. This will erase an existing one if already present."
	@echo "    build"
	@echo "        Attempts to build the project targetting the xc7a35t (Basys3), using Vivado."
	@echo "    clean"
	@echo "        Erases any Vivado project files or build artifacts present."


.SILENT: validate_test_environment
validate_test_environment:
	# Check for Python, VUnit, and GHDL.
	if [ -z "$(PYTHON)" ] || [ -z "$(PIP)" ]; then \
		echo "Did not find python and/or pip."; \
		exit 1; \
	fi

	if ! pip freeze | grep -qe '^vunit_hdl.*$$'; then \
		echo "Did not find VUnit installed in Python's packages."; \
		exit 1; \
	fi

	if [ -z "$(shell command -v ghdl 2>/dev/null)" ]; then \
		echo "Did not find GHDL installed."; \
		exit 1; \
	fi

.SILENT: validate_vivado_presence
validate_vivado_presence:
	if [ -z "$(shell command -v vivado 2>/dev/null)" ]; then \
		echo "Did not find vivado in your PATH."; \
		exit 1; \
	fi

	if [ -z "$(PYTHON)" ] || [ -z "$(PIP)" ]; then \
		echo "Did not find python and/or pip."; \
		exit 1; \
	fi

VUNIT_OUTPUT_PATH := /tmp/vunit_out

test: validate_test_environment
	@echo "Running unit tests..."
	@$(PYTHON) ./run.py --gtkwave-fmt=ghw -p $(CORECOUNT) -o $(VUNIT_OUTPUT_PATH)

verify:
	@echo "This functionality is not yet implemented."
	@exit 1

eject: $(PROJECT_DIR)/.did_eject_$(PROJECT_NAME)

build: bitstream

clean:
	@echo "Cleaning VUnit files..."
	rm -rf vunit_out $(VUNIT_OUTPUT_PATH)
	@echo "Cleaning Vivado files..."
	rm -rf vivado .Xil impl_stats.json board.bit
	@echo "Cleaning RISC-V build artifacts..."
	$(MAKE) -C programs clean

$(PROJECT_DIR)/.did_eject_$(PROJECT_NAME): export VIVADO_PROJECT_NAME=$(PROJECT_NAME)
$(PROJECT_DIR)/.did_eject_$(PROJECT_NAME): export VIVADO_PROJECT_DIRECTORY=$(PROJECT_DIR)
$(PROJECT_DIR)/.did_eject_$(PROJECT_NAME): export VIVADO_PART_NAME=xc7a35tcpg236-1
$(PROJECT_DIR)/.did_eject_$(PROJECT_NAME): export TOP_LEVEL_MODULE_NAME=$(PROJECT_TOP_LEVEL_ENTITY)
$(PROJECT_DIR)/.did_eject_$(PROJECT_NAME): export VIVADO_DESIGN_SRC_ROOT=./src
$(PROJECT_DIR)/.did_eject_$(PROJECT_NAME): export VIVADO_CONSTR_SRC_ROOT=./constr
$(PROJECT_DIR)/.did_eject_$(PROJECT_NAME): $(SOURCES) | validate_vivado_presence
	@vivado -mode batch -nolog -nojournal -notrace -source scripts/eject.tcl
	@touch $@

$(PROJECT_DIR)/$(PROJECT_NAME).runs/synth_1/__synthesis_is_complete__: export VIVADO_PROJECT_XPR=$(PROJECT_DIR)/$(PROJECT_NAME).xpr
$(PROJECT_DIR)/$(PROJECT_NAME).runs/synth_1/__synthesis_is_complete__: export VIVADO_JOBS=$(CORECOUNT)
$(PROJECT_DIR)/$(PROJECT_NAME).runs/synth_1/__synthesis_is_complete__: $(PROJECT_DIR)/.did_eject_$(PROJECT_NAME) | validate_vivado_presence
	@vivado -mode batch -nolog -nojournal -notrace -source scripts/synth.tcl

synth: $(PROJECT_DIR)/$(PROJECT_NAME).runs/synth_1/__synthesis_is_complete__

$(PROJECT_DIR)/$(PROJECT_NAME).runs/impl_1/$(PROJECT_TOP_LEVEL_ENTITY)_routed.dcp: export VIVADO_PROJECT_XPR=$(PROJECT_DIR)/$(PROJECT_NAME).xpr
$(PROJECT_DIR)/$(PROJECT_NAME).runs/impl_1/$(PROJECT_TOP_LEVEL_ENTITY)_routed.dcp: export VIVADO_JOBS=$(CORECOUNT)
$(PROJECT_DIR)/$(PROJECT_NAME).runs/impl_1/$(PROJECT_TOP_LEVEL_ENTITY)_routed.dcp: $(PROJECT_DIR)/$(PROJECT_NAME).runs/synth_1/__synthesis_is_complete__ | validate_vivado_presence
	@vivado -mode batch -nolog -nojournal -notrace -source scripts/impl.tcl
	touch $@

impl: $(PROJECT_DIR)/$(PROJECT_NAME).runs/impl_1/$(PROJECT_TOP_LEVEL_ENTITY)_routed.dcp

impl_stats.json: export VIVADO_PROJECT_XPR=$(PROJECT_DIR)/$(PROJECT_NAME).xpr
impl_stats.json: $(PROJECT_DIR)/$(PROJECT_NAME).runs/impl_1/$(PROJECT_TOP_LEVEL_ENTITY)_routed.dcp
	@vivado -mode batch -nolog -nojournal -notrace -source scripts/stats.tcl

stats: impl_stats.json
	@$(PYTHON) ./scripts/print_stats.py ./impl_stats.json

$(PROJECT_DIR)/$(PROJECT_NAME).runs/impl_1/$(PROJECT_TOP_LEVEL_ENTITY).bit: export VIVADO_PROJECT_XPR=$(PROJECT_DIR)/$(PROJECT_NAME).xpr
$(PROJECT_DIR)/$(PROJECT_NAME).runs/impl_1/$(PROJECT_TOP_LEVEL_ENTITY).bit: export VIVADO_JOBS=$(CORECOUNT)
$(PROJECT_DIR)/$(PROJECT_NAME).runs/impl_1/$(PROJECT_TOP_LEVEL_ENTITY).bit: $(PROJECT_DIR)/$(PROJECT_NAME).runs/impl_1/$(PROJECT_TOP_LEVEL_ENTITY)_routed.dcp | validate_vivado_presence
	@vivado -mode batch -nolog -nojournal -notrace -source scripts/bitstream.tcl

bitstream: $(PROJECT_DIR)/$(PROJECT_NAME).runs/impl_1/$(PROJECT_TOP_LEVEL_ENTITY).bit
	@cp $(PROJECT_DIR)/$(PROJECT_NAME).runs/impl_1/$(PROJECT_TOP_LEVEL_ENTITY).bit ./

compile_tests:
	$(MAKE) -C programs
	@$(PYTHON) programs/marshal.py
