foreach required_env {M1_RUN_ID M1_SIM_CASE} {
    if {![info exists ::env($required_env)] || $::env($required_env) eq ""} { error "$required_env is required" }
}
set run_id $::env(M1_RUN_ID); set case_id $::env(M1_SIM_CASE)
set m1_root [file normalize [file join [file dirname [info script]] ..]]
set run_root [file join $m1_root build runs $run_id]
if {![file exists [file join $run_root .m1_generated_directory]]} { error "unsafe M1 run root" }
if {![regexp {^M1D_TC([0-9][0-9])_} $case_id -> n]} { error "invalid M1-D case" }
set name "d$n"; set dir [file join $run_root sim $name]
create_project -force $name $dir -part xc7z020clg400-2
add_files -norecurse [list [file join $m1_root rtl m1_axis_source_pkg.sv] \
 [file join $m1_root rtl m1_pattern_engine.sv] [file join $m1_root rtl m1_packet_source.sv] \
 [file join $m1_root sim m1c_packet_checker.sv] [file join $m1_root sim tb_m1_control_source.sv]]
set_property top tb_m1_control_source [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
set_property -name xsim.simulate.xsim.more_options -value "-testplusarg M1_CASE=$case_id" -objects [get_filesets sim_1]
update_compile_order -fileset sim_1
set pass [file join $dir ${name}.sim sim_1 behav xsim m1d_test.pass]
if {[file exists $pass]} {file delete -force $pass}
launch_simulation -simset sim_1 -mode behavioral
if {![file exists $pass]} {error "M1-D sentinel missing: $pass"}
puts "M1D_SIM_SENTINEL_PASS case=$case_id file=$pass"
