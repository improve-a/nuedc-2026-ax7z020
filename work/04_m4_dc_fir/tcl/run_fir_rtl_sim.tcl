set script_dir [file dirname [file normalize [info script]]]
set m4_dir [file dirname $script_dir]
set project_root [expr {[info exists ::env(M4_FIR_RTL_PROJECT)] ? $::env(M4_FIR_RTL_PROJECT) : [file join $m4_dir generated fir_rtl_sim]}]
set vector_path [expr {[info exists ::env(M4_FIR_RTL_VECTOR)] ? $::env(M4_FIR_RTL_VECTOR) : [file join $m4_dir vectors fir_rtl_vectors.txt]}]
set report_path [expr {[info exists ::env(M4_FIR_RTL_REPORT)] ? $::env(M4_FIR_RTL_REPORT) : [file join $m4_dir reports fir_rtl_observed.txt]}]
set vector_path [string map {\\ /} [file normalize $vector_path]]
set report_path [string map {\\ /} [file normalize $report_path]]
file mkdir $project_root
set project_file [file join $project_root project m4_fir_rtl.xpr]
if {[file exists $project_file]} {
    open_project $project_file
} else {
    create_project -force m4_fir_rtl [file join $project_root project] -part xc7z020clg400-2
    source [file join $m4_dir generated fir_ip_config.tcl]
    m4_create_fir_ip m4_fir_core
    generate_target all [get_ips m4_fir_core]
}
add_files -fileset sources_1 [list \
    [file join $m4_dir rtl fir_bypass_delay.sv] \
    [file join $m4_dir rtl fir_wrapper.sv] \
    [file join $m4_dir rtl post_scale_quantizer.sv]]
add_files -fileset sim_1 [file join $m4_dir tb fir_wrapper_tb.sv]
set_property top fir_wrapper_tb [get_filesets sim_1]
set more_options [format {-testplusarg VECTOR_PATH=%s -testplusarg REPORT_PATH=%s} $vector_path $report_path]
set_property -name xsim.simulate.xsim.more_options -value $more_options -objects [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
launch_simulation
run all
close_sim
set data_width [get_property CONFIG.Data_Width [get_ips m4_fir_core]]
set output_width [get_property CONFIG.Output_Width [get_ips m4_fir_core]]
set output_ready [get_property CONFIG.M_DATA_Has_TREADY [get_ips m4_fir_core]]
set fd [open $report_path a]
puts $fd "FORMAL_IP_CONFIG_DATA_WIDTH=$data_width"
puts $fd "FORMAL_IP_CONFIG_OUTPUT_WIDTH=$output_width"
puts $fd "FORMAL_IP_CONFIG_M_DATA_HAS_TREADY=$output_ready"
close $fd
puts "M4_FIR_RTL_SIM_TCL_PASS"
exit 0
