set script_dir [file dirname [file normalize [info script]]]
set m4_dir [file dirname $script_dir]
set project_root [expr {[info exists ::env(M4_PIPELINE_PROJECT)] ? $::env(M4_PIPELINE_PROJECT) : [file join $m4_dir generated fir_rtl_sim]}]
set vector_path [expr {[info exists ::env(M4_PIPELINE_VECTOR)] ? $::env(M4_PIPELINE_VECTOR) : [file join $m4_dir vectors pipeline_vectors.txt]}]
set report_path [expr {[info exists ::env(M4_PIPELINE_REPORT)] ? $::env(M4_PIPELINE_REPORT) : [file join $m4_dir reports pipeline_observed.txt]}]
set vector_path [string map {\\ /} [file normalize $vector_path]]
set report_path [string map {\\ /} [file normalize $report_path]]
set project_file [file join $project_root project m4_fir_rtl.xpr]
if {![file exists $project_file]} { error "formal FIR project is missing; run M4-D first" }
open_project $project_file
add_files -fileset sources_1 [list \
    [file join $m4_dir rtl format_adapter.sv] \
    [file join $m4_dir rtl dc_blocker.sv] \
    [file join $m4_dir rtl fir_bypass_delay.sv] \
    [file join $m4_dir rtl fir_wrapper.sv] \
    [file join $m4_dir rtl post_scale_quantizer.sv] \
    [file join $m4_dir rtl debug_tap_replica.sv] \
    [file join $m4_dir rtl m4_dsp_pipeline.sv] \
    [file join $m4_dir .. 01_m1_axis_source rtl m1_axis_source_pkg.sv] \
    [file join $m4_dir .. 01_m1_axis_source rtl m1_pattern_engine.sv] \
    [file join $m4_dir .. 01_m1_axis_source rtl m1_axis_stream_source.sv]]
add_files -fileset sim_1 [file join $m4_dir tb m4_dsp_pipeline_tb.sv]
set_property top m4_dsp_pipeline_tb [get_filesets sim_1]
set more_options [format {-testplusarg VECTOR_PATH=%s -testplusarg REPORT_PATH=%s} $vector_path $report_path]
set_property -name xsim.simulate.xsim.more_options -value $more_options -objects [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
launch_simulation
run all
close_sim
puts "M4_PIPELINE_SIM_TCL_PASS"
exit 0
