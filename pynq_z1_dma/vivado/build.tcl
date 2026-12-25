# Usage: vivado -mode batch -source vivado/build.tcl -tclargs /path/to/pynq-z1_board_files
set root [file dirname [file dirname [file normalize [info script]]]]
if {$argc < 1} {
    error "Pass the PYNQ-Z1 board repository directory as the first argument"
}
set board_repo [file normalize [lindex $argv 0]]
puts "Board repository: $board_repo"
set board_xml [file join $board_repo pynq-z1 1.0 board.xml]
if {![file exists $board_xml]} {
    error "Board XML does not exist: $board_xml"
}
puts "Found board XML: $board_xml"
foreach companion {preset.xml part0_pins.xml} {
    if {![file exists [file join [file dirname $board_xml] $companion]]} {
        error "Missing board companion file: $companion"
    }
}
# Register the repository before project creation/board discovery.
set_param board.repoPaths [list $board_repo]
puts "Registered board repositories: [get_param board.repoPaths]"
create_project stream_add_z1 $root/build/vivado -part xc7z020clg400-1 -force
# Do not suppress warnings: XML/schema/device problems should be visible.
set all_boards [get_board_parts *]
puts "Available board definitions: $all_boards"
set boards {}
foreach board $all_boards {
    if {[string match -nocase "*pynq-z1*" $board]} {
        lappend boards $board
    }
}
puts "Matching board definitions: $boards"
if {[llength $boards] == 0} {
    error "PYNQ-Z1 was not registered; inspect the board-loading warnings above"
}
set_property board_part [lindex [lsort -dictionary $boards] end] [current_project]
set repo $root/hls/stream_add_project/solution1/impl/ip
if {![file exists $repo/component.xml]} {error "Build/export the HLS IP first: $repo"}
set_property ip_repo_paths [list $repo] [current_project]
update_ip_catalog
create_bd_design design_1
create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7:* ps7
apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 -config {make_external "FIXED_IO, DDR" apply_board_preset "1" Master "Disable" Slave "Disable"} [get_bd_cells ps7]
set_property -dict [list CONFIG.PCW_USE_M_AXI_GP0 {1} CONFIG.PCW_USE_S_AXI_HP0 {1} CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ {100}] [get_bd_cells ps7]
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_dma:* axi_dma_0
set_property -dict [list CONFIG.c_include_sg {0} CONFIG.c_sg_length_width {23} CONFIG.c_m_axis_mm2s_tdata_width {32} CONFIG.c_s_axis_s2mm_tdata_width {32} CONFIG.c_include_mm2s_dre {0} CONFIG.c_include_s2mm_dre {0}] [get_bd_cells axi_dma_0]
create_bd_cell -type ip -vlnv fastml.org:tutorial:stream_add:1.0 stream_add_0
# AXI automation creates interconnect, clocks and synchronized resets.
foreach pin {axi_dma_0/S_AXI_LITE stream_add_0/s_axi_control} {
 apply_bd_automation -rule xilinx.com:bd_rule:axi4 -config {Master "/ps7/M_AXI_GP0" Clk_master "/ps7/FCLK_CLK0 (100 MHz)" Clk_slave "/ps7/FCLK_CLK0 (100 MHz)" Clk_xbar "/ps7/FCLK_CLK0 (100 MHz)"} [get_bd_intf_pins $pin]
}
# Wire the DMA memory path explicitly. Do not ask AXI automation to
# infer an HP0 target from an unconnected DMA master (2026.2 rejects it).
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:* dma_memory_interconnect
set_property -dict [list CONFIG.NUM_SI {2} CONFIG.NUM_MI {1}] [get_bd_cells dma_memory_interconnect]
connect_bd_intf_net [get_bd_intf_pins axi_dma_0/M_AXI_MM2S] [get_bd_intf_pins dma_memory_interconnect/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins axi_dma_0/M_AXI_S2MM] [get_bd_intf_pins dma_memory_interconnect/S01_AXI]
connect_bd_intf_net [get_bd_intf_pins dma_memory_interconnect/M00_AXI] [get_bd_intf_pins ps7/S_AXI_HP0]

# Reuse the synchronized active-low peripheral reset created for control AXI.
set dma_reset_net [get_bd_nets -quiet -of_objects [get_bd_pins axi_dma_0/axi_resetn]]
if {[llength $dma_reset_net] != 1} {
    error "Control automation did not connect DMA axi_resetn; inspect reset wiring"
}
set pl_clock_net [get_bd_nets -of_objects [get_bd_pins ps7/FCLK_CLK0]]
# Connect any still-unconnected clock pins; already connected clocks must
# belong to the same FCLK0 domain.
set clock_pins [concat \
    [get_bd_pins -of_objects [get_bd_cells dma_memory_interconnect] -filter {TYPE == clk}] \
    [get_bd_pins -of_objects [get_bd_cells axi_dma_0] -filter {TYPE == clk}] \
    [get_bd_pins ps7/S_AXI_HP0_ACLK]]
foreach pin $clock_pins {
    set pl_clock_net [get_bd_nets -quiet -of_objects [get_bd_pins ps7/FCLK_CLK0]]
    set nets [get_bd_nets -quiet -of_objects $pin]
    if {[llength $nets] == 0} {
        connect_bd_net [get_bd_pins ps7/FCLK_CLK0] $pin
    } elseif {$nets ne $pl_clock_net} {
        error "Unexpected clock domain on $pin: $nets"
    }
}
foreach pin [get_bd_pins -of_objects [get_bd_cells dma_memory_interconnect] -filter {TYPE == rst}] {
    connect_bd_net -net $dma_reset_net $pin
}
connect_bd_intf_net [get_bd_intf_pins axi_dma_0/M_AXIS_MM2S] [get_bd_intf_pins stream_add_0/in_stream]
connect_bd_intf_net [get_bd_intf_pins stream_add_0/out_stream] [get_bd_intf_pins axi_dma_0/S_AXIS_S2MM]
assign_bd_address
validate_bd_design
save_bd_design
generate_target all [get_files design_1.bd]
set wrappers [make_wrapper -files [get_files design_1.bd] -top]
add_files -norecurse $wrappers
set_property top design_1_wrapper [current_fileset]
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
open_run impl_1
report_timing_summary -file $root/build/timing_summary.rpt
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {error "Implementation did not complete"}
set worst [get_timing_paths -quiet -max_paths 1]
if {[llength $worst] == 0} {error "No timing paths found; review clocks"}
if {[get_property SLACK $worst] < 0} {error "Timing failed; review build/timing_summary.rpt"}
file mkdir $root/overlay
file copy -force $root/build/vivado/stream_add_z1.runs/impl_1/design_1_wrapper.bit $root/overlay/stream_add_z1.bit
set hwh [glob $root/build/vivado/stream_add_z1.gen/sources_1/bd/design_1/hw_handoff/*.hwh]
file copy -force [lindex $hwh 0] $root/overlay/stream_add_z1.hwh
puts "Overlay exported to $root/overlay; inspect timing_summary.rpt before deployment"
