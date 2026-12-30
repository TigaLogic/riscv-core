# An explicit CORE selects one regression. Keep single-cycle as the sim default.
ALL_REGRESSIONS := $(if $(filter undefined,$(origin CORE)),yes,no)
CORE ?= single_cycle
SIM ?= iverilog
SUITE ?=
export CORE SIM SUITE
.PHONY: sim test regression synth impl coremark help
sim synth impl:
	@bash scripts/regression/run.sh $@

coremark:
ifeq ($(ALL_REGRESSIONS),yes)
	@CORE=all bash scripts/benchmarks/run_coremark.sh
else
	@bash scripts/benchmarks/run_coremark.sh
endif

test: sim

regression:
ifeq ($(ALL_REGRESSIONS),yes)
	@set -e; for core in single_cycle multi_cycle pipeline5; do \
		CORE=$$core bash scripts/regression/run.sh regression; \
	done
else
	@bash scripts/regression/run.sh $@
endif

help:
	@echo 'make sim | test | regression | synth | impl CORE=single_cycle|multi_cycle|pipeline5'
	@echo 'test runs the system smoke test. regression without CORE runs all three cores.'
	@echo 'Lab 01/02: SIM=iverilog (default) or xsim. Lab 03 uses both and Vivado for unit synthesis.'
	@echo 'Optional Lab 02/03 ISA subset: SUITE=/path/to/riscv-tests'
	@echo 'impl builds a PYNQ-Z2 bitstream without programming hardware.'
	@echo 'make coremark [MODE=debug|full] [CORE=single_cycle|multi_cycle|pipeline5] [DIV_STEPS=1|2|4]'
	@echo 'Defaults to full RTL simulation of all five configurations. Optional COREMARK_DIR=/path/to/coremark.'
