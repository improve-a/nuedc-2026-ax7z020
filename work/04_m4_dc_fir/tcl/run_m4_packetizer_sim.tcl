set script_dir [file dirname [file normalize [info script]]]
set m4_dir [file dirname $script_dir]
set project_root [file normalize $::env(M4_PACKETIZER_PROJECT)]
set report_path [string map {\\ /} [file normalize $::env(M4_PACKETIZER_REPORT)]]
file mkdir $project_root
create_project -force m4_packetizer [file join $project_root project] -part xc7z020clg400-2
add_files -fileset sources_1 [file join $m4_dir rtl m4_debug_packetizer.sv]
add_files -fileset sim_1 [file join $m4_dir tb m4_debug_packetizer_tb.sv]
set_property top m4_debug_packetizer_tb [get_filesets sim_1]
set_property -name xsim.simulate.xsim.more_options -value [format {-testplusarg REPORT_PATH=%s} $report_path] -objects [get_filesets sim_1]
update_compile_order -fileset sources_1;update_compile_order -fileset sim_1
launch_simulation
close_sim
puts "M4_PACKETIZER_TCL_PASS"
exit 0
