if {![info exists ::env(G_BUILD_ROOT)] || $::env(G_BUILD_ROOT) eq ""} {error {G_BUILD_ROOT required}}
set root [file normalize $::env(G_BUILD_ROOT)]
set xpr [file join $root vivado_project g_topic_completion.xpr]
open_project $xpr
set_property STEPS.PHYS_OPT_DESIGN.IS_ENABLED true [get_runs impl_1]
launch_runs synth_1 -jobs 4
wait_on_run synth_1
set synth_status [get_property STATUS [get_runs synth_1]]
if {[string first {Complete} $synth_status] < 0} {error "G synthesis failed: $synth_status"}
puts "G_FULL_SYNTH_PASS status=$synth_status"
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
set impl_status [get_property STATUS [get_runs impl_1]]
if {[string first {Complete} $impl_status] < 0} {error "G implementation failed: $impl_status"}
open_run impl_1
set reports [file join $root reports]; file mkdir $reports
report_timing_summary -delay_type min_max -max_paths 100 -report_unconstrained -file [file join $reports timing_summary.rpt]
report_timing -delay_type min_max -max_paths 100 -file [file join $reports timing_paths.rpt]
report_clock_interaction -file [file join $reports clock_interaction.rpt]
report_cdc -details -file [file join $reports cdc.rpt]
report_drc -file [file join $reports drc.rpt]
report_methodology -file [file join $reports methodology.rpt]
report_utilization -hierarchical -file [file join $reports utilization_hierarchical.rpt]
report_utilization -file [file join $reports utilization.rpt]
report_io -file [file join $reports io.rpt]
report_clocks -file [file join $reports clocks.rpt]
check_timing -verbose -file [file join $reports check_timing.rpt]
set setup [get_timing_paths -delay_type max -max_paths 1 -nworst 1]
set hold [get_timing_paths -delay_type min -max_paths 1 -nworst 1]
set wns [expr {[llength $setup] ? [get_property SLACK [lindex $setup 0]] : "N/A"}]
set whs [expr {[llength $hold] ? [get_property SLACK [lindex $hold 0]] : "N/A"}]
set drc_errors [llength [get_drc_violations -quiet -filter {SEVERITY == Error}]]
set failures [list]
if {![string is double -strict $wns] || $wns < 0.0} {lappend failures "WNS=$wns"}
if {![string is double -strict $whs] || $whs < 0.0} {lappend failures "WHS=$whs"}
if {$drc_errors != 0} {lappend failures "DRC_ERRORS=$drc_errors"}
set util [report_utilization -return_string]
set metrics [open [file join $reports build_metrics.txt] w]
puts $metrics "SYNTH_STATUS=$synth_status\nIMPL_STATUS=$impl_status\nWNS=$wns\nWHS=$whs\nDRC_ERROR_COUNT=$drc_errors"
puts $metrics $util
set bit [file join $root vivado_project g_topic_completion.runs impl_1 g_system_wrapper.bit]
if {![file exists $bit] || [file size $bit] == 0} {lappend failures {BITSTREAM_MISSING}}
set hardware [file join $root hardware]; file mkdir $hardware
set hwdef [file join $hardware g_system.hwdef]
set hdf [file join $hardware g_system.hdf]
write_hwdef -force -file $hwdef
set saved [pwd]; cd $hardware
write_sysdef -force -hwdef $hwdef -bitfile $bit -file $hdf
cd $saved
puts $metrics "BITSTREAM=$bit\nHDF=$hdf"
close $metrics
if {![file exists $hdf] || [file size $hdf] == 0} {lappend failures {HDF_MISSING}}
if {[llength $failures]} {error "G_FULL_BUILD_GATE_FAIL [join $failures {; }]"}
puts "G_TIMING_PASS WNS=$wns WHS=$whs"
puts "G_DRC_PASS errors=$drc_errors"
puts "G_BITSTREAM_HDF_PASS bit=$bit hdf=$hdf"
puts {G_FULL_BUILD_PASS}
close_project

