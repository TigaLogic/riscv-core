CORE ?= single_cycle
SIM ?= iverilog
SUITE ?=
export CORE SIM SUITE
.PHONY: sim regression synth impl coremark
sim regression synth impl coremark:
	@bash scripts/regression/run.sh $@
