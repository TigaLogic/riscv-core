top=rv32im_multicycle_system
board=pynq_z2_multicycle_top
mhz=50
# control_pkg defaults: 8192 words each at 0 and 0x10000. Board enables M.
synthesis=(scripts/synthesis/multi_cycle/run_step07_synth.sh rv32im)
units=(control_pkg synchronous_instruction_memory synchronous_data_memory multicycle_decoder
       multicycle_lsu datapath control_unit multiplier_dsp divider_iterative multicycle_mdu
       rv32im_multicycle_core rv32im_multicycle_core_window rv32im_multicycle_system rv32im_integration)
# No CoreMark port yet. Production RTL has no include directories.
# The regression monitor includes verification/cores/multi_cycle/assertions.
