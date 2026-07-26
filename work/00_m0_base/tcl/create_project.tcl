# Vivado 2019.1 batch Tcl. Requires environment variable M0_RUN_ID.
if {![info exists ::env(M0_RUN_ID)] || $::env(M0_RUN_ID) eq ""} { error "M0_RUN_ID is required" }
set run_id $::env(M0_RUN_ID)
set m0_root [file normalize [file join [file dirname [info script]] ..]]
set run_root [file join $m0_root build runs $run_id]
if {![file exists [file join $run_root .m0_generated_directory]]} { error "Unsafe or missing M0 run directory: $run_root" }
if {[string first "2019.1" [version -short]] != 0} { error "Vivado 2019.1 required; actual [version -short]" }
set ip_root [file join $run_root ip_repo m0_ctrl_regs_1.0]
if {![file exists [file join $ip_root component.xml]]} { source [file join $m0_root tcl package_ip.tcl] }

set project_dir [file join $run_root vivado_project]
create_project -force m0_base $project_dir -part xc7z020clg400-2
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]
add_files -norecurse [glob -nocomplain [file join $m0_root rtl *.sv]]
set_property file_type Verilog [get_files [file join $m0_root rtl m0_domain_support.sv]]
set_property file_type Verilog [get_files [file join $m0_root rtl m0_test_event_gen.sv]]
set_property file_type Verilog [get_files [file join $m0_root rtl reset_request_inverter.sv]]
add_files -fileset constrs_1 -norecurse [file join $m0_root xdc m0_timing.xdc]
set_property ip_repo_paths [file join $run_root ip_repo] [current_project]
update_ip_catalog
cd $project_dir
source [file join $m0_root tcl create_bd.tcl]
set bd_file [get_files */m0_system.bd]
generate_target all $bd_file
make_wrapper -files $bd_file -top -import
set_property top m0_system_wrapper [current_fileset]
update_compile_order -fileset sources_1
puts "CREATE_PROJECT_PASS [current_project]"
close_project
