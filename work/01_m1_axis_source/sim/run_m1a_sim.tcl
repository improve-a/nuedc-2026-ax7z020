# Vivado 2019.1 batch Tcl. M1_RUN_ID and M1_SIM_CASE are mandatory.
if {![info exists ::env(M1_RUN_ID)] || $::env(M1_RUN_ID) eq ""} {
    error "M1_RUN_ID is required"
}
if {![info exists ::env(M1_SIM_CASE)] || $::env(M1_SIM_CASE) eq ""} {
    error "M1_SIM_CASE is required"
}

set run_id $::env(M1_RUN_ID)
set case_id $::env(M1_SIM_CASE)
set m1_root [file normalize [file join [file dirname [info script]] ..]]
set run_root [file join $m1_root build runs $run_id]

if {![file exists [file join $run_root .m1_generated_directory]]} {
    error "Unsafe or missing M1 run directory: $run_root"
}

set project_dir [file join $run_root sim $case_id]
create_project -force $case_id $project_dir -part xc7z020clg400-2
add_files -norecurse [list \
    [file join $m1_root rtl m1_axis_source_pkg.sv] \
    [file join $m1_root rtl m1_pattern_engine.sv] \
    [file join $m1_root sim tb_m1_pattern_engine.sv]]
set_property top tb_m1_pattern_engine [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
set_property -name xsim.simulate.xsim.more_options \
    -value "-testplusarg M1_CASE=$case_id" \
    -objects [get_filesets sim_1]
update_compile_order -fileset sim_1

set xsim_dir [file join $project_dir ${case_id}.sim sim_1 behav xsim]
set pass_file [file join $xsim_dir m1_test.pass]
if {[file exists $pass_file]} {
    file delete -force $pass_file
}

launch_simulation -simset sim_1 -mode behavioral

if {![file exists $pass_file]} {
    error "Simulation did not create PASS sentinel: $pass_file"
}

puts "M1_SIM_SENTINEL_PASS case=$case_id file=$pass_file"
puts "M1_A_CASE_PASS $case_id"
