if {![info exists ::env(M3_BUILD_ROOT)] || $::env(M3_BUILD_ROOT) eq ""} {error "M3_BUILD_ROOT required"}
set m3 [file normalize [file join [file dirname [info script]] ..]]
set repo [file normalize [file join $m3 .. ..]]
set root [file normalize $::env(M3_BUILD_ROOT)]
if {![file exists [file join $root .m3_generated_full]]} {error "unsafe M3 build root"}
set projdir [file join $root vivado_project]
create_project -force m3_an9238_acquisition $projdir -part xc7z020clg400-2
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]
set_property XPM_LIBRARIES {XPM_CDC XPM_MEMORY XPM_FIFO} [current_project]
set_property ip_repo_paths [file join $root ip_repo] [current_project]
update_ip_catalog
set inv_file [file join $repo work 02_m2_dma_ddr rtl reset_request_inverter.sv]
add_files -norecurse $inv_file
set_property file_type Verilog [get_files $inv_file]
add_files -fileset constrs_1 -norecurse [file join $m3 xdc m3_an9238_ad1.xdc]
set dac_xdc [file join $m3 xdc m3_an9767_j20.xdc]
add_files -fileset constrs_1 -norecurse $dac_xdc
# The J20 file contains hierarchical ODDR source queries. Read it only after
# synthesis, when packaged M3 implementation cells are available.
set_property USED_IN_SYNTHESIS false [get_files $dac_xdc]
source [file join $m3 tcl create_m3_bd.tcl]
set bd_file [get_files */m3_system.bd]
generate_target all $bd_file
make_wrapper -files $bd_file -top -import
set_property top m3_system_wrapper [current_fileset]
update_compile_order -fileset sources_1
puts "M3_PROJECT_REBUILD_PASS"
close_project
