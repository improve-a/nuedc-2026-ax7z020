# Vivado 2019.1 batch Tcl. Requires environment variable M0_RUN_ID.
if {![info exists ::env(M0_RUN_ID)] || $::env(M0_RUN_ID) eq ""} { error "M0_RUN_ID is required" }
set run_id $::env(M0_RUN_ID)
set m0_root [file normalize [file join [file dirname [info script]] ..]]
set run_root [file join $m0_root build runs $run_id]
if {![file exists [file join $run_root .m0_generated_directory]]} { error "Unsafe or missing M0 run directory: $run_root" }
set ip_root [file join $run_root ip_repo m0_ctrl_regs_1.0]
set pack_project [file join $run_root ip_packager_project]
file mkdir [file dirname $ip_root]

create_project -force m0_ctrl_regs_pack $pack_project -part xc7z020clg400-2
add_files -norecurse [list \
    [file join $m0_root ip_src m0_ctrl_regs_axi.sv] \
    [file join $m0_root ip_src m0_ctrl_regs_v1_0.sv]]
set_property top m0_ctrl_regs_v1_0 [current_fileset]
update_compile_order -fileset sources_1
ipx::package_project -root_dir $ip_root -vendor user.org -library user -taxonomy /UserIP -import_files -set_current true -force
set core [ipx::current_core]
set_property name m0_ctrl_regs $core
set_property display_name {M0 AXI-Lite Control Registers} $core
set_property description {NUEDC M0 32-bit AXI4-Lite control and status register bank} $core
set_property version 1.0 $core
set_property vendor user.org $core
set_property library user $core
ipx::infer_bus_interfaces xilinx.com:interface:aximm_rtl:1.0 $core
ipx::infer_bus_interfaces xilinx.com:signal:clock_rtl:1.0 $core
ipx::infer_bus_interfaces xilinx.com:signal:reset_rtl:1.0 $core
ipx::associate_bus_interfaces -busif S_AXI -clock S_AXI_ACLK $core
set busif [ipx::get_bus_interfaces S_AXI -of_objects $core]
if {[llength $busif] != 1} { error "S_AXI interface was not inferred" }
set_property interface_mode slave $busif
set mmaps [ipx::get_memory_maps -of_objects $core]
if {[llength $mmaps] == 0} {
    set mmap [ipx::add_memory_map S_AXI $core]
    set block [ipx::add_address_block Reg $mmap]
} else {
    set mmap [lindex $mmaps 0]
    set blocks [ipx::get_address_blocks -of_objects $mmap]
    if {[llength $blocks] == 0} { set block [ipx::add_address_block Reg $mmap] } else { set block [lindex $blocks 0] }
}
set_property range 65536 $block
set_property width 32 $block
ipx::check_integrity -quiet $core
ipx::save_core $core
close_project
puts "IP_PACKAGE_PASS $ip_root"
