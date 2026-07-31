foreach name {M3_BUILD_ROOT} {if {![info exists ::env($name)] || $::env($name) eq ""} {error "$name required"}}
set m3 [file normalize [file join [file dirname [info script]] ..]]
set repo [file normalize [file join $m3 .. ..]]
set root [file normalize $::env(M3_BUILD_ROOT)]
if {![file exists [file join $root .m3_generated_full]]} {error "unsafe M3 build root $root"}
set ip_repo [file join $root ip_repo]
file mkdir $ip_repo

# Package the frozen M1/M2 subsystem from its tracked sources without editing it.
set m2_ip [file join $ip_repo m2_stream_subsystem_1.0]
create_project -force m2_stream_subsystem_pack [file join $root pack_m2] -part xc7z020clg400-2
add_files -norecurse [list \
    [file join $repo work 01_m1_axis_source rtl m1_axis_source_pkg.sv] \
    [file join $repo work 01_m1_axis_source rtl m1_pattern_engine.sv] \
    [file join $repo work 01_m1_axis_source rtl m1_status_error.sv] \
    [file join $repo work 01_m1_axis_source rtl m1_packet_source.sv] \
    [file join $repo work 01_m1_axis_source rtl m1_top.sv] \
    [file join $repo work 02_m2_dma_ddr rtl m2_axis_dma_adapter.sv] \
    [file join $repo work 02_m2_dma_ddr rtl m2_source_reset_ctrl.sv] \
    [file join $repo work 02_m2_dma_ddr rtl m2_ctrl_regs_axi.sv] \
    [file join $repo work 02_m2_dma_ddr rtl m2_stream_subsystem.sv]]
set_property top m2_stream_subsystem [current_fileset]
update_compile_order -fileset sources_1
ipx::package_project -root_dir $m2_ip -vendor user.org -library user -taxonomy /UserIP -import_files -set_current true -force
set core [ipx::current_core]
set_property name m2_stream_subsystem $core
set_property display_name {Frozen M2 AXI Stream Source Subsystem} $core
set_property version 1.0 $core
ipx::infer_bus_interfaces xilinx.com:interface:aximm_rtl:1.0 $core
ipx::infer_bus_interfaces xilinx.com:interface:axis_rtl:1.0 $core
ipx::infer_bus_interfaces xilinx.com:signal:clock_rtl:1.0 $core
ipx::infer_bus_interfaces xilinx.com:signal:reset_rtl:1.0 $core
set s_axi [ipx::get_bus_interfaces S_AXI -of_objects $core]
set m_axis [ipx::get_bus_interfaces M_AXIS -of_objects $core]
if {[llength $s_axi] != 1 || [llength $m_axis] != 1} {error "M2 interface inference failed"}
ipx::associate_bus_interfaces -busif S_AXI -clock S_AXI_ACLK $core
ipx::associate_bus_interfaces -busif M_AXIS -clock S_AXI_ACLK $core
set mmaps [ipx::get_memory_maps -of_objects $core]
if {[llength $mmaps] == 0} {set mmap [ipx::add_memory_map S_AXI $core]} else {set mmap [lindex $mmaps 0]}
set blocks [ipx::get_address_blocks -of_objects $mmap]
if {[llength $blocks] == 0} {set block [ipx::add_address_block Reg $mmap]} else {set block [lindex $blocks 0]}
set_property range 65536 $block
set_property width 32 $block
ipx::check_integrity -quiet $core
ipx::save_core $core
close_project
puts "M3_PACKAGE_M2_FROZEN_IP_PASS"

# Package the new M3 acquisition and packet-safe mux subsystem.
set m3_ip [file join $ip_repo m3_top_1.0]
create_project -force m3_top_pack [file join $root pack_m3] -part xc7z020clg400-2
set_property XPM_LIBRARIES {XPM_CDC XPM_MEMORY XPM_FIFO} [current_project]
set rtl [list \
    [file join $m3 rtl m3_pkg.sv] [file join $m3 rtl adc_reset_sync.sv] \
    [file join $m3 rtl cdc_toggle_sync.sv] [file join $m3 rtl cdc_snapshot.sv] \
    [file join $m3 rtl adc_clocking.sv] [file join $m3 rtl an9767_ctrl_cdc.sv] \
    [file join $m3 rtl an9767_test_source.sv] [file join $m3 rtl an9767_dac1_interface.sv] \
    [file join $m3 rtl adc_test_source.sv] \
    [file join $m3 rtl adc_input_capture.sv] [file join $m3 rtl adc_async_fifo.sv] \
    [file join $m3 rtl sample_format.sv] [file join $m3 rtl adc_debug_packetizer.sv] \
    [file join $m3 rtl m3_dma_source_mux.sv] [file join $m3 rtl m3_capture_controller.sv] \
    [file join $m3 rtl m3_ctrl_regs.sv] [file join $m3 rtl m3_top.sv]]
add_files -norecurse $rtl
set_property top m3_top [current_fileset]
update_compile_order -fileset sources_1
ipx::package_project -root_dir $m3_ip -vendor user.org -library user -taxonomy /UserIP -import_files -set_current true -force
set core [ipx::current_core]
set_property name m3_top $core
set_property display_name {M3 AN9238 Acquisition and AN9767 Safe Stimulus Subsystem} $core
set_property description {AN9238 AD1 capture plus independent AN9767 DAC1 J20 safe test stimulus and static-safe DAC2} $core
set_property version 1.0 $core
ipx::infer_bus_interfaces xilinx.com:interface:aximm_rtl:1.0 $core
ipx::infer_bus_interfaces xilinx.com:interface:axis_rtl:1.0 $core
ipx::infer_bus_interfaces xilinx.com:signal:clock_rtl:1.0 $core
ipx::infer_bus_interfaces xilinx.com:signal:reset_rtl:1.0 $core
foreach bus {S_AXI S_AXIS_M1 M_AXIS M_AXIS_M4 S_AXIS_M4_PACKET} {
    if {[llength [ipx::get_bus_interfaces $bus -of_objects $core]] != 1} {error "M3 interface inference failed: $bus"}
    ipx::associate_bus_interfaces -busif $bus -clock S_AXI_ACLK $core
}
set s_axi [ipx::get_bus_interfaces S_AXI -of_objects $core]
set mmaps [ipx::get_memory_maps -of_objects $core]
if {[llength $mmaps] == 0} {set mmap [ipx::add_memory_map S_AXI $core]} else {set mmap [lindex $mmaps 0]}
set blocks [ipx::get_address_blocks -of_objects $mmap]
if {[llength $blocks] == 0} {set block [ipx::add_address_block Reg $mmap]} else {set block [lindex $blocks 0]}
set_property range 65536 $block
set_property width 32 $block
ipx::check_integrity -quiet $core
ipx::save_core $core
close_project
puts "M3_PACKAGE_ACQUISITION_IP_PASS"

# Package the M4 stream subsystem with the formally characterized FIR Compiler.
set m4 [file normalize [file join $repo work 04_m4_dc_fir]]
set m4_ip [file join $ip_repo m4_stream_subsystem_1.0]
create_project -force m4_stream_subsystem_pack [file join $root pack_m4] -part xc7z020clg400-2
set_property XPM_LIBRARIES {XPM_CDC XPM_MEMORY XPM_FIFO} [current_project]
source [file join $m4 generated fir_ip_config.tcl]
m4_create_fir_ip m4_fir_core
generate_target all [get_ips m4_fir_core]
add_files -norecurse [list \
    [file join $m4 rtl format_adapter.sv] \
    [file join $m4 rtl dc_blocker.sv] \
    [file join $m4 rtl fir_bypass_delay.sv] \
    [file join $m4 rtl fir_wrapper.sv] \
    [file join $m4 rtl post_scale_quantizer.sv] \
    [file join $m4 rtl debug_tap_replica.sv] \
    [file join $m4 rtl m4_dsp_pipeline.sv] \
    [file join $m4 rtl m4_debug_packetizer.sv] \
    [file join $m4 rtl m4_ctrl_regs_axi.sv] \
    [file join $m4 rtl m4_stream_subsystem.sv]]
set_property top m4_stream_subsystem [current_fileset]
update_compile_order -fileset sources_1
ipx::package_project -root_dir $m4_ip -vendor user.org -library user -taxonomy /UserIP -import_files -set_current true -force
set core [ipx::current_core]
set_property name m4_stream_subsystem $core
set_property display_name {M4 Bit-Accurate DC FIR Stream Subsystem} $core
set_property description {M4 AXI-Lite controlled 44-cycle DC/FIR pipeline and 18-bit debug packetizer} $core
set_property version 1.0 $core
ipx::infer_bus_interfaces xilinx.com:interface:aximm_rtl:1.0 $core
ipx::infer_bus_interfaces xilinx.com:interface:axis_rtl:1.0 $core
ipx::infer_bus_interfaces xilinx.com:signal:clock_rtl:1.0 $core
ipx::infer_bus_interfaces xilinx.com:signal:reset_rtl:1.0 $core
foreach bus {S_AXI S_AXIS_CANONICAL M_AXIS_PACKET} {
    if {[llength [ipx::get_bus_interfaces $bus -of_objects $core]] != 1} {error "M4 interface inference failed: $bus"}
    ipx::associate_bus_interfaces -busif $bus -clock S_AXI_ACLK $core
}
set s_axi [ipx::get_bus_interfaces S_AXI -of_objects $core]
set mmaps [ipx::get_memory_maps -of_objects $core]
if {[llength $mmaps] == 0} {set mmap [ipx::add_memory_map S_AXI $core]} else {set mmap [lindex $mmaps 0]}
set blocks [ipx::get_address_blocks -of_objects $mmap]
if {[llength $blocks] == 0} {set block [ipx::add_address_block Reg $mmap]} else {set block [lindex $blocks 0]}
set_property range 65536 $block
set_property width 32 $block
ipx::check_integrity -quiet $core
ipx::save_core $core
close_project
puts "M4_PACKAGE_STREAM_SUBSYSTEM_PASS"
