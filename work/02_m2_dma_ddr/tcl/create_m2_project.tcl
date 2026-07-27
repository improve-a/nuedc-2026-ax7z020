# Create the formal M2 Vivado project from tracked sources only.
foreach name {M2_RUN_ID M2_BUILD_ROOT} {
    if {![info exists ::env($name)] || $::env($name) eq ""} { error "$name required" }
}
if {[string first "2019.1" [version -short]] != 0} { error "Vivado 2019.1 required; actual [version -short]" }
set m2 [file normalize [file join [file dirname [info script]] ..]]
set run_root [file normalize $::env(M2_BUILD_ROOT)]
if {![file exists [file join $run_root .m2_generated_directory]]} { error "Unsafe M2 run directory $run_root" }
set ip_root [file join $run_root ip_repo m2_stream_subsystem_1.0]
if {![file exists [file join $ip_root component.xml]]} { source [file join $m2 tcl package_m2_ip.tcl] }

set project_dir [file join $run_root vivado_project]
create_project -force m2_dma_ddr $project_dir -part xc7z020clg400-2
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]
add_files -norecurse [file join $m2 rtl reset_request_inverter.sv]
set_property file_type Verilog [get_files [file join $m2 rtl reset_request_inverter.sv]]
set_property ip_repo_paths [file join $run_root ip_repo] [current_project]
update_ip_catalog
cd $project_dir
source [file join $m2 tcl create_m2_bd.tcl]
set bd_file [get_files */m2_system.bd]
generate_target all $bd_file
make_wrapper -files $bd_file -top -import
set_property top m2_system_wrapper [current_fileset]
update_compile_order -fileset sources_1
report_ip_status -file [file join $run_root reports m2_ip_status.rpt]
puts "M2C_PROJECT_CREATE_PASS [current_project]"
close_project
