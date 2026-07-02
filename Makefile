# Large makefile.
PYTHON := $(shell command -v python3 2> /dev/null || command -v python 2> /dev/null)
PIP := $(shell command -v pip3 2> /dev/null || command -v pip 2> /dev/null)
CORECOUNT := $(shell nproc 2>/dev/null || getconf _NPROCESSORS_ONLN)

.PHONY: help test verify eject build clean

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
	@echo "        Generates a Vivado .xpr file that can be used to open the project in Vivado."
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

test: validate_test_environment
	@echo "Running unit tests..."
	@$(PYTHON) ./run.py --gtkwave-fmt=ghw -p $(CORECOUNT)

verify:
	@echo "This functionality is not yet implemented."
	@exit 1

eject:
	@echo "This functionality is not yet implemented."
	@exit 1

build:
	@echo "This functionality is not yet implemented."
	@exit 1

clean:
	@echo "This functionality is not yet implemented."
	@exit 1
