if {![info exists ::env(M0_RUN_ID)] || $::env(M0_RUN_ID) eq ""} { error "M0_RUN_ID is required" }
set m0_root [file normalize [file join [file dirname [info script]] ..]]
set xpr [file join $m0_root build runs $::env(M0_RUN_ID) vivado_project m0_base.xpr]
open_project $xpr
open_bd_design [get_files */m0_system.bd]
puts "RESET_CELL_PROPERTIES_BEGIN"
report_property [get_bd_cells proc_sys_reset_0]
puts "RESET_PIN_PROPERTIES_BEGIN"
report_property [get_bd_pins proc_sys_reset_0/ext_reset_in]
close_project
