if {![info exists ::env(M4_REPO_ROOT)] || ![info exists ::env(M4_OOC_ROOT)]} {
    error "M4_REPO_ROOT and M4_OOC_ROOT are required"
}

set repo [file normalize $::env(M4_REPO_ROOT)]
set out  [file normalize $::env(M4_OOC_ROOT)]
set m4   [file join $repo work 04_m4_dc_fir]

file mkdir $out
create_project m4_ooc [file join $out project] -part xc7z020clg400-2 -force
set sv_sources [list \
    [file join $m4 rtl dc_blocker.sv] \
    [file join $m4 rtl fir_wrapper.sv] \
    [file join $m4 rtl fir_bypass_delay.sv] \
    [file join $m4 rtl post_scale_quantizer.sv] \
    [file join $m4 rtl format_adapter.sv] \
    [file join $m4 rtl debug_tap_replica.sv] \
    [file join $m4 rtl m4_dsp_pipeline.sv] \
    [file join $m4 rtl m4_debug_packetizer.sv] \
    [file join $m4 rtl m4_ctrl_regs_axi.sv] \
    [file join $m4 rtl m4_stream_subsystem.sv]]
foreach source $sv_sources {
    if {![file exists $source]} { error "M4 OOC source missing: $source" }
}
read_verilog -sv $sv_sources
source [file join $m4 generated fir_ip_config.tcl]
m4_create_fir_ip m4_fir_core
generate_target all [get_ips m4_fir_core]
set_property generate_synth_checkpoint false [get_files m4_fir_core.xci]
set_property top m4_stream_subsystem [current_fileset]
update_compile_order -fileset sources_1
synth_design -top m4_stream_subsystem -part xc7z020clg400-2 -mode out_of_context
create_clock -name m4_clk -period 10.000 [get_ports S_AXI_ACLK]

set reports [file join $out reports]
file mkdir $reports
report_utilization -file [file join $reports utilization.rpt]
report_timing_summary -delay_type min_max -check_timing_verbose -max_paths 20 -file [file join $reports timing_summary.rpt]
report_drc -file [file join $reports drc.rpt]
report_cdc -details -file [file join $reports cdc.rpt]
write_checkpoint -force [file join $out m4_stream_subsystem_ooc.dcp]

set setup_paths [get_timing_paths -quiet -delay_type max -max_paths 1]
set hold_paths  [get_timing_paths -quiet -delay_type min -max_paths 1]
if {[llength $setup_paths] == 0 || [llength $hold_paths] == 0} {
    error "M4 OOC timing paths missing"
}
set wns [get_property SLACK [lindex $setup_paths 0]]
set whs [get_property SLACK [lindex $hold_paths 0]]
set drc_errors [get_drc_violations -quiet -filter {SEVERITY == Error}]
puts "M4_OOC_WNS=$wns"
puts "M4_OOC_WHS=$whs"
puts "M4_OOC_DRC_ERROR_COUNT=[llength $drc_errors]"
if {$wns < 0.0 || $whs < 0.0 || [llength $drc_errors] != 0} {
    error "M4 OOC timing/DRC gate failed"
}
puts "M4_OOC_TOP_PASS top=m4_stream_subsystem"
puts "M4_OOC_SYNTH_PASS"
