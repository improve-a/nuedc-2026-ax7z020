# Vivado 2019.1 batch Tcl. M1_RUN_ID, M1_SIM_CASE and M1_SEED are mandatory.
foreach required_env {M1_RUN_ID M1_SIM_CASE M1_SEED} {
    if {![info exists ::env($required_env)] || $::env($required_env) eq ""} {
        error "$required_env is required"
    }
}

set run_id $::env(M1_RUN_ID)
set case_id $::env(M1_SIM_CASE)
set seed $::env(M1_SEED)
set m1_root [file normalize [file join [file dirname [info script]] ..]]
set run_root [file join $m1_root build runs $run_id]

if {![file exists [file join $run_root .m1_generated_directory]]} {
    error "Unsafe or missing M1 run directory: $run_root"
}

if {![regexp {^M1B_TC([0-9][0-9])_} $case_id -> case_number]} {
    error "Invalid M1-B case identifier: $case_id"
}
# Keep generated Vivado paths short enough for the Windows 260-character limit.
# The full case identifier remains in plusargs, logs and machine markers.
set project_name "b$case_number"
set project_dir [file join $run_root sim $project_name]
create_project -force $project_name $project_dir -part xc7z020clg400-2
add_files -norecurse [list \
    [file join $m1_root rtl m1_axis_source_pkg.sv] \
    [file join $m1_root rtl m1_pattern_engine.sv] \
    [file join $m1_root rtl m1_axis_stream_source.sv] \
    [file join $m1_root sim m1_axis_scoreboard.sv] \
    [file join $m1_root sim m1_axis_stream_checker.sv] \
    [file join $m1_root sim tb_m1_axis_stream_source.sv]]
set_property top tb_m1_axis_stream_source [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
set_property -name xsim.simulate.xsim.more_options \
    -value "-testplusarg M1_CASE=$case_id -testplusarg M1_SEED=$seed" \
    -objects [get_filesets sim_1]
update_compile_order -fileset sim_1

set xsim_dir [file join $project_dir ${project_name}.sim sim_1 behav xsim]
set pass_file [file join $xsim_dir m1b_test.pass]
if {[file exists $pass_file]} {
    file delete -force $pass_file
}

launch_simulation -simset sim_1 -mode behavioral

if {![file exists $pass_file]} {
    error "Simulation did not create M1-B PASS sentinel: $pass_file"
}

puts "M1B_SIM_SENTINEL_PASS case=$case_id seed=$seed file=$pass_file"
puts "M1_B_CASE_PASS $case_id"
