top=rv32im_system_top
board=pynq_z2_top
mhz=6.25
# 256 words per memory, IMEM at 0, DMEM at 0x1000 in the test system.
synthesis=(scripts/synthesis/single_cycle/run_rv32im_synth.sh 125 rv32im)
units=(imem pc fetch rf immgen alu decoder branch next_pc dmem lsu mdu rv32i rv32im_decoder rv32im)
# No CoreMark port yet. Production RTL has no include directories.
