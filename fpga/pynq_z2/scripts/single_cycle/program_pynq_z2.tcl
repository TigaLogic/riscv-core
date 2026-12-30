# Program a single connected XC7Z020 through JTAG and confirm configuration.
# Usage: vivado -mode batch -source program_pynq_z2.tcl -tclargs <bitstream>
if {[llength $argv] != 1} {
    error "Specify the timing-qualified .bit file"
}
set bitstream [file normalize [lindex $argv 0]]
if {![file isfile $bitstream] || [file extension $bitstream] ne ".bit"} {
    error "Bitstream file is missing or invalid: $bitstream"
}

open_hw_manager
connect_hw_server -url localhost:3121
set targets [get_hw_targets]
puts "JTAG targets: $targets"
if {[llength $targets] != 1} {
    error "Expected exactly one connected JTAG target"
}
current_hw_target [lindex $targets 0]
open_hw_target
set devices [get_hw_devices]
puts "JTAG devices: $devices"
set fpga_devices [get_hw_devices -quiet xc7z020*]
if {[llength $fpga_devices] != 1} {
    error "Expected exactly one XC7Z020 FPGA"
}
set fpga [lindex $fpga_devices 0]
current_hw_device $fpga
puts "Selected FPGA: $fpga, PART=[get_property PART $fpga]"
refresh_hw_device -update_hw_probes false $fpga
report_property $fpga -file device_before.rpt

# Assign the volatile PL configuration file.
set_property PROGRAM.FILE $bitstream $fpga
set_property PROBES.FILE {} $fpga
set_property FULL_PROBES.FILE {} $fpga
puts "Programming file: [get_property PROGRAM.FILE $fpga]"
program_hw_devices $fpga
refresh_hw_device -update_hw_probes false $fpga
report_property $fpga -file device_after.rpt
set done [get_property {REGISTER.IR.BIT5_DONE} $fpga]
puts "FPGA configuration DONE: $done"
if {![string is true -strict $done]} {
    error "Configuration DONE was not asserted"
}
set ilas [get_hw_ilas -quiet -of_objects $fpga]
puts "Detected ILA cores: [llength $ilas]"
puts "JTAG configuration completed and DONE verified"
close_hw_target
disconnect_hw_server
close_hw_manager
