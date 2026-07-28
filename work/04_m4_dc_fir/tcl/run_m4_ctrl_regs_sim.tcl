set script_dir [file dirname [file normalize [info script]]]
set m4_dir [file dirname $script_dir]
set project_root [expr {[info exists ::env(M4_CTRL_PROJECT)] ? $::env(M4_CTRL_PROJECT) : [file join $m4_dir generated ctrl_regs_sim]}]
set report_path [expr {[info exists ::env(M4_CTRL_REPORT)] ? $::env(M4_CTRL_REPORT) : [file join $m4_dir reports m4_ctrl_regs_observed.txt]}]
set report_path [string map {\\ /} [file normalize $report_path]]
file mkdir $project_root
create_project -force m4_ctrl_regs [file join $project_root project] -part xc7z020clg400-2
add_files -fileset sources_1 [file join $m4_dir rtl m4_ctrl_regs_axi.sv]
add_files -fileset sim_1 [file join $m4_dir tb m4_ctrl_regs_tb.sv]
set_property top m4_ctrl_regs_tb [get_filesets sim_1]
set_property -name xsim.simulate.xsim.more_options -value [format {-testplusarg REPORT_PATH=%s} $report_path] -objects [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
launch_simulation
close_sim
puts "M4_CONTROL_REGS_TCL_PASS"
exit 0
