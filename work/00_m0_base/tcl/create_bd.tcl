# Sourced by create_project.tcl under Vivado 2019.1. Requires M0_RUN_ID.
if {![info exists ::env(M0_RUN_ID)] || $::env(M0_RUN_ID) eq ""} { error "M0_RUN_ID is required" }
set run_id $::env(M0_RUN_ID)
set m0_root [file normalize [file join [file dirname [info script]] ..]]
set run_root [file join $m0_root build runs $run_id]
if {![file exists [file join $run_root .m0_generated_directory]]} { error "Unsafe or missing M0 run directory: $run_root" }

create_bd_design m0_system
set ps [create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7:5.5 processing_system7_0]
source -notrace [file join $m0_root config ax7z020_ps7_properties.tcl]
if {![info exists m0_ps7_properties]} { error "m0_ps7_properties was not defined" }
set_property -dict $m0_ps7_properties $ps

set rst [create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 proc_sys_reset_0]
# C_EXT_RESET_HIGH is read-only in Vivado 2019.1 and is derived from the
# ACTIVE_HIGH metadata on reset_request_inverter/reset_out.  C_AUX is writable.
set_property CONFIG.C_AUX_RESET_HIGH {1} $rst
set ic  [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:2.1 axi_interconnect_0]
set_property -dict [list CONFIG.NUM_SI {1} CONFIG.NUM_MI {1}] $ic
set regs [create_bd_cell -type ip -vlnv user.org:user:m0_ctrl_regs:1.0 m0_ctrl_regs_0]
set_property CONFIG.C_S_AXI_ADDR_WIDTH {16} $regs
if {[get_property CONFIG.C_S_AXI_ADDR_WIDTH $regs] ne "16"} { error "M0 AXI address width must be 16" }
set domains [create_bd_cell -type module -reference m0_domain_support m0_domain_support_0]
set events  [create_bd_cell -type module -reference m0_test_event_gen m0_test_event_gen_0]
set inv [create_bd_cell -type module -reference reset_request_inverter resetn_inverter_0]
set c0 [create_bd_cell -type ip -vlnv xilinx.com:ip:xlconstant:1.1 const_zero_0]
set_property -dict [list CONFIG.CONST_VAL {0} CONFIG.CONST_WIDTH {1}] $c0
set c1 [create_bd_cell -type ip -vlnv xilinx.com:ip:xlconstant:1.1 const_one_0]
set_property -dict [list CONFIG.CONST_VAL {1} CONFIG.CONST_WIDTH {1}] $c1

make_bd_intf_pins_external [get_bd_intf_pins $ps/DDR]
set_property name DDR [get_bd_intf_ports DDR_0]
make_bd_intf_pins_external [get_bd_intf_pins $ps/FIXED_IO]
set_property name FIXED_IO [get_bd_intf_ports FIXED_IO_0]
connect_bd_intf_net [get_bd_intf_pins $ps/M_AXI_GP0] [get_bd_intf_pins $ic/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins $ic/M00_AXI] [get_bd_intf_pins $regs/S_AXI]

set fclk [get_bd_pins $ps/FCLK_CLK0]
foreach pin [list \
    $ps/M_AXI_GP0_ACLK $ic/ACLK $ic/S00_ACLK $ic/M00_ACLK \
    $regs/S_AXI_ACLK $domains/axi_clk $domains/proc_clk $domains/adc_clk \
    $events/axi_clk $rst/slowest_sync_clk] {
    connect_bd_net $fclk [get_bd_pins $pin]
}

connect_bd_net [get_bd_pins $ps/FCLK_RESET0_N] [get_bd_pins $inv/resetn_in]
connect_bd_net [get_bd_pins $inv/reset_out] [get_bd_pins $rst/ext_reset_in]
connect_bd_net [get_bd_pins $c0/dout] [get_bd_pins $rst/aux_reset_in] [get_bd_pins $rst/mb_debug_sys_rst]
connect_bd_net [get_bd_pins $c1/dout] [get_bd_pins $rst/dcm_locked]
connect_bd_net [get_bd_pins $rst/interconnect_aresetn] \
    [get_bd_pins $ic/ARESETN] [get_bd_pins $ic/S00_ARESETN] [get_bd_pins $ic/M00_ARESETN]
connect_bd_net [get_bd_pins $rst/peripheral_aresetn] [get_bd_pins $regs/S_AXI_ARESETN]
connect_bd_net [get_bd_pins $rst/peripheral_reset] \
    [get_bd_pins $domains/axi_reset] [get_bd_pins $domains/system_reset_request] [get_bd_pins $events/axi_reset]

connect_bd_net [get_bd_pins $domains/axi_ready_o] [get_bd_pins $regs/axi_ready_i]
connect_bd_net [get_bd_pins $domains/proc_ready_sync_o] [get_bd_pins $regs/proc_ready_i]
connect_bd_net [get_bd_pins $domains/adc_ready_sync_o] [get_bd_pins $regs/adc_ready_i]
connect_bd_net [get_bd_pins $events/test_event_o] [get_bd_pins $regs/test_event_i]

set slave_seg [get_bd_addr_segs $regs/S_AXI/reg0]
if {[llength $slave_seg] != 1} { error "Expected one m0_ctrl_regs_0/S_AXI/reg0 address segment" }
assign_bd_address -offset 0x43C00000 -range 64K \
    -target_address_space [get_bd_addr_spaces $ps/Data] $slave_seg
validate_bd_design
foreach reset_property [list CONFIG.C_EXT_RESET_HIGH CONFIG.C_AUX_RESET_HIGH] {
    set reset_value [get_property $reset_property $rst]
    if {$reset_value ne "1"} { error "$reset_property must be 1; actual $reset_value" }
}
save_bd_design

set report_file [file join $run_root reports m0_ps7_final_properties.txt]
file mkdir [file dirname $report_file]
set fh [open $report_file w]
puts $fh "PART=[get_property PART [current_project]]"
puts $fh "VLNV=[get_property VLNV $ps]"
foreach key [lsort [dict keys $m0_ps7_properties]] {
    set value [get_property $key $ps]
    puts $fh "$key=$value"
}
close $fh
puts "BD_PASS"
