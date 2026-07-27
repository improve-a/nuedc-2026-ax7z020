# Vivado 2019.1 batch Tcl. Requires the M2 run environment.
foreach name {M2_RUN_ID M2_BUILD_ROOT} {
    if {![info exists ::env($name)] || $::env($name) eq ""} { error "$name required" }
}
set repo [file normalize [file join [file dirname [info script]] .. .. ..]]
set m2 [file normalize [file join [file dirname [info script]] ..]]
set run_root [file normalize $::env(M2_BUILD_ROOT)]
if {![file exists [file join $run_root .m2_generated_directory]]} { error "Unsafe M2 run directory $run_root" }
set ip_root [file join $run_root ip_repo m2_stream_subsystem_1.0]
set pack_project [file join $run_root ip_packager_project]

create_project -force m2_stream_subsystem_pack $pack_project -part xc7z020clg400-2
add_files -norecurse [list \
    [file join $repo work 01_m1_axis_source rtl m1_axis_source_pkg.sv] \
    [file join $repo work 01_m1_axis_source rtl m1_pattern_engine.sv] \
    [file join $repo work 01_m1_axis_source rtl m1_status_error.sv] \
    [file join $repo work 01_m1_axis_source rtl m1_packet_source.sv] \
    [file join $repo work 01_m1_axis_source rtl m1_top.sv] \
    [file join $m2 rtl m2_axis_dma_adapter.sv] \
    [file join $m2 rtl m2_source_reset_ctrl.sv] \
    [file join $m2 rtl m2_ctrl_regs_axi.sv] \
    [file join $m2 rtl m2_stream_subsystem.sv]]
set_property top m2_stream_subsystem [current_fileset]
update_compile_order -fileset sources_1
ipx::package_project -root_dir $ip_root -vendor user.org -library user -taxonomy /UserIP -import_files -set_current true -force
set core [ipx::current_core]
set_property name m2_stream_subsystem $core
set_property display_name {M2 AXI Stream Source Subsystem} $core
set_property description {M2 control registers and direct M1 AXI-Stream packet source} $core
set_property version 1.0 $core
ipx::infer_bus_interfaces xilinx.com:interface:aximm_rtl:1.0 $core
ipx::infer_bus_interfaces xilinx.com:interface:axis_rtl:1.0 $core
ipx::infer_bus_interfaces xilinx.com:signal:clock_rtl:1.0 $core
ipx::infer_bus_interfaces xilinx.com:signal:reset_rtl:1.0 $core
set s_axi [ipx::get_bus_interfaces S_AXI -of_objects $core]
set m_axis [ipx::get_bus_interfaces M_AXIS -of_objects $core]
if {[llength $s_axi] != 1 || [llength $m_axis] != 1} { error "Expected S_AXI and M_AXIS bus interfaces" }
set_property interface_mode slave $s_axi
set_property interface_mode master $m_axis
ipx::associate_bus_interfaces -busif S_AXI -clock S_AXI_ACLK $core
ipx::associate_bus_interfaces -busif M_AXIS -clock S_AXI_ACLK $core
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
puts "M2C_IP_PACKAGE_PASS $ip_root"
