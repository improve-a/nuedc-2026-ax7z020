if {![info exists ::env(M2_OOC_ROOT)]} { error "M2_OOC_ROOT required" }
set repo [file normalize [file join [file dirname [info script]] .. .. ..]]
set m2 [file normalize [file join [file dirname [info script]] ..]]
create_project -force m2_ooc $::env(M2_OOC_ROOT) -part xc7z020clg400-2
set files [list \
    [file join $repo work 01_m1_axis_source rtl m1_axis_source_pkg.sv] \
    [file join $repo work 01_m1_axis_source rtl m1_pattern_engine.sv] \
    [file join $repo work 01_m1_axis_source rtl m1_status_error.sv] \
    [file join $repo work 01_m1_axis_source rtl m1_packet_source.sv] \
    [file join $repo work 01_m1_axis_source rtl m1_top.sv] \
    [file join $m2 rtl m2_axis_dma_adapter.sv] \
    [file join $m2 rtl m2_source_reset_ctrl.sv] \
    [file join $m2 rtl m2_ctrl_regs_axi.sv] \
    [file join $m2 rtl m2_stream_subsystem.sv]]
add_files -norecurse $files
set_property top m2_stream_subsystem [current_fileset]
update_compile_order -fileset sources_1
synth_design -top m2_stream_subsystem -part xc7z020clg400-2 -mode out_of_context
create_clock -name s_axi_clk -period 20.000 [get_ports S_AXI_ACLK]
report_utilization -file [file join $::env(M2_OOC_ROOT) utilization.rpt]
report_timing_summary -file [file join $::env(M2_OOC_ROOT) timing.rpt]
puts "M2B_OOC_SYNTHESIS_PASS"
close_project
