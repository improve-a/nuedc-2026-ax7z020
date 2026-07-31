if {![info exists ::env(G_BUILD_ROOT)] || $::env(G_BUILD_ROOT) eq ""} {error {G_BUILD_ROOT required}}
set g [file normalize [file join [file dirname [info script]] ..]]
set repo [file normalize [file join $g .. ..]]
set root [file normalize $::env(G_BUILD_ROOT)]
if {![file exists [file join $root .g_generated_full]]} {error "unsafe G build root $root"}
create_project -force g_topic_completion [file join $root vivado_project] -part xc7z020clg400-2
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]
set_property XPM_LIBRARIES {XPM_CDC XPM_MEMORY XPM_FIFO} [current_project]
set_property ip_repo_paths [list [file join $root ip_repo] [file join $g vendor_ip]] [current_project]
update_ip_catalog
add_files -norecurse [list \
    [file join $repo work 02_m2_dma_ddr rtl reset_request_inverter.sv] \
    [file join $g rtl g_fir_input_adapter.sv] [file join $g rtl g_fir_output_fanout.sv] \
    [file join $g rtl g_fft_config_gate.sv] [file join $g rtl g_fft_output_packer.sv] \
    [file join $repo work 07_hdmi_7inch_debug rtl hdmi_fixed_clock.v] \
    [file join $repo work 07_hdmi_7inch_debug rtl g_video_clock_buffer.v]]
foreach file [list [file join $repo work 02_m2_dma_ddr rtl reset_request_inverter.sv] \
    [file join $g rtl g_fir_input_adapter.sv] [file join $g rtl g_fir_output_fanout.sv] \
    [file join $g rtl g_fft_config_gate.sv] [file join $g rtl g_fft_output_packer.sv] \
    [file join $repo work 07_hdmi_7inch_debug rtl hdmi_fixed_clock.v] \
    [file join $repo work 07_hdmi_7inch_debug rtl g_video_clock_buffer.v]] {
    set_property file_type Verilog [get_files $file]
}
add_files -fileset constrs_1 -norecurse [file join $repo work 03_m3_an9238_acquisition xdc m3_an9238_ad1.xdc]
set dac_xdc [file join $repo work 03_m3_an9238_acquisition xdc m3_an9767_j20.xdc]
add_files -fileset constrs_1 -norecurse $dac_xdc
set_property USED_IN_SYNTHESIS false [get_files $dac_xdc]
add_files -fileset constrs_1 -norecurse [file join $g xdc g_hdmi_key.xdc]
source [file join $g tcl create_g_bd.tcl]
set bd [get_files */g_system.bd]
generate_target all $bd
make_wrapper -files $bd -top -import
set_property top g_system_wrapper [current_fileset]
update_compile_order -fileset sources_1
puts {G_PROJECT_CREATE_PASS}
close_project
