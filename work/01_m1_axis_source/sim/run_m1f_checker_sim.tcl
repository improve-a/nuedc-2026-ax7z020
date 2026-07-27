set case_id $::env(M1_SIM_CASE);set run_id $::env(M1_RUN_ID);set root [file normalize [file join [file dirname [info script]] ..]];set rr [file join $root build runs $run_id]
if {![regexp {^M1F_CHK([0-9][0-9])_} $case_id -> n]} {error "invalid M1-F checker case"};if {![file exists [file join $rr .m1_generated_directory]]} {error "unsafe run root"}
set name "fk$n";set dir [file join $rr sim $name];create_project -force $name $dir -part xc7z020clg400-2
add_files -norecurse [list [file join $root sim m1_axis_protocol_checker.sv] [file join $root sim tb_m1_checker_negative.sv]]
set_property top tb_m1_checker_negative [get_filesets sim_1];set_property xsim.simulate.runtime all [get_filesets sim_1];set_property -name xsim.simulate.xsim.more_options -value "-testplusarg M1_CASE=$case_id" -objects [get_filesets sim_1];update_compile_order -fileset sim_1
set pass [file join $dir ${name}.sim sim_1 behav xsim m1f_checker.pass];launch_simulation -simset sim_1 -mode behavioral;if {![file exists $pass]} {error "checker classified sentinel missing"}
