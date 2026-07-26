# Vivado 2019.1 batch Tcl. Requires environment variable M0_RUN_ID.
if {![info exists ::env(M0_RUN_ID)] || $::env(M0_RUN_ID) eq ""} { error "M0_RUN_ID is required" }
set run_id $::env(M0_RUN_ID)
set m0_root [file normalize [file join [file dirname [info script]] ..]]
set run_root [file join $m0_root build runs $run_id]
if {![file exists [file join $run_root .m0_generated_directory]]} { error "Unsafe or missing M0 run directory: $run_root" }
set xpr [file join $run_root vivado_project m0_base.xpr]
if {![file exists $xpr]} { error "M0 project does not exist: $xpr" }
open_project $xpr
open_bd_design [get_files */m0_system.bd]
validate_bd_design
save_bd_design
close_bd_design [current_bd_design]

reset_run synth_1
launch_runs synth_1 -jobs 4
wait_on_run synth_1
set synth_status [get_property STATUS [get_runs synth_1]]
if {[string first "Complete" $synth_status] < 0} { error "Synthesis failed: $synth_status" }
puts "SYNTHESIS_PASS status=$synth_status"

launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
set impl_status [get_property STATUS [get_runs impl_1]]
if {[string first "Complete" $impl_status] < 0} { error "Implementation/bitstream failed: $impl_status" }
open_run impl_1
set report_dir [file join $run_root reports]
file mkdir $report_dir
report_timing_summary -delay_type max -max_paths 20 -report_unconstrained -file [file join $report_dir timing_summary.rpt]
report_clocks -file [file join $report_dir clocks.rpt]
report_utilization -hierarchical -file [file join $report_dir utilization.rpt]
report_drc -file [file join $report_dir drc.rpt]
report_cdc -details -file [file join $report_dir cdc.rpt]
check_timing -verbose -file [file join $report_dir check_timing.rpt]
set worst_paths [get_timing_paths -delay_type max -max_paths 1 -nworst 1]
set wns [expr {[llength $worst_paths] ? [get_property SLACK [lindex $worst_paths 0]] : "N/A"}]
set bitfile [file join $run_root vivado_project m0_base.runs impl_1 m0_system_wrapper.bit]
if {![file exists $bitfile]} { error "Bitstream file not found: $bitfile" }
set fh [open [file join $report_dir build_metrics.txt] w]
puts $fh "SYNTH_STATUS=$synth_status"
puts $fh "IMPL_STATUS=$impl_status"
puts $fh "WNS=$wns"
puts $fh "BITSTREAM=$bitfile"
close $fh
puts "IMPLEMENTATION_PASS status=$impl_status WNS=$wns"
puts "BITSTREAM_PASS $bitfile"
close_project
