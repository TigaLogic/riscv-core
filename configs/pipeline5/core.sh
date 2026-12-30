top=rv32im_pipeline_system
board=pynq_z2_pipeline_top
# Same pinout, timing exceptions and self-test as Lab 02.
constraint_core=multi_cycle
mhz=50
synthesis=(scripts/synthesis/pipeline5/run_rv32im_synth.sh)
units=(pipeline_register fetch_stage decode_stage execute_stage memory_stage
       writeback_stage pipeline_control forwarding_unit hazard_detection branch_flush
       instruction_memory_adapter multiplier_pipelined divider_restoring pipeline_mdu
       execution_control)
