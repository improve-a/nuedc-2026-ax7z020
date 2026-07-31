set script_dir [file dirname [file normalize [info script]]]
set m4_dir [file dirname $script_dir]
set root_dir [file dirname [file dirname $m4_dir]]
set project_root [expr {[info exists ::env(M4_DC_PROJECT)] ? $::env(M4_DC_PROJECT) : [file join $m4_dir generated dc_rtl_sim]}]
set vector_path [expr {[info exists ::env(M4_DC_VECTOR)] ? $::env(M4_DC_VECTOR) : [file join $m4_dir vectors dc_rtl_vectors.txt]}]
set report_path [expr {[info exists ::env(M4_DC_REPORT)] ? $::env(M4_DC_REPORT) : [file join $m4_dir reports dc_rtl_observed.txt]}]
set vector_path [string map {\\ /} [file normalize $vector_path]]
set report_path [string map {\\ /} [file normalize $report_path]]
file mkdir $project_root
create_project -force m4_dc_rtl [file join $project_root project] -part xc7z020clg400-2
add_files -fileset sources_1 [file join $m4_dir rtl dc_blocker.sv]
add_files -fileset sim_1 [file join $m4_dir tb dc_blocker_tb.sv]
set_property top dc_blocker_tb [get_filesets sim_1]
set more_options [format {-testplusarg VECTOR_PATH=%s -testplusarg REPORT_PATH=%s} $vector_path $report_path]
set_property -name xsim.simulate.xsim.more_options -value $more_options -objects [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
launch_simulation
run all
close_sim
puts "M4_DC_RTL_SIM_TCL_PASS"
exit 0
