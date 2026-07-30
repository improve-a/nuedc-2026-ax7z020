if {![info exists ::env(HDMI_BUILD_ROOT)] || $::env(HDMI_BUILD_ROOT) eq ""} {
    error {HDMI_BUILD_ROOT required}
}
set root [file normalize $::env(HDMI_BUILD_ROOT)]
set xpr [file join $root vivado_project hdmi_colorbar_720p60.xpr]
open_project $xpr
set_property STEPS.PHYS_OPT_DESIGN.IS_ENABLED true [get_runs impl_1]
launch_runs synth_1 -jobs 4
wait_on_run synth_1
set synth_status [get_property STATUS [get_runs synth_1]]
if {[string first {Complete} $synth_status] < 0} {error "HDMI synthesis failed: $synth_status"}
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
set impl_status [get_property STATUS [get_runs impl_1]]
if {[string first {Complete} $impl_status] < 0} {error "HDMI implementation failed: $impl_status"}

open_run impl_1
set reports [file join $root reports]
file mkdir $reports
report_timing_summary -delay_type min_max -max_paths 100 -report_unconstrained -file [file join $reports timing_summary.rpt]
report_clocks -file [file join $reports clocks.rpt]
report_drc -file [file join $reports drc.rpt]
report_utilization -file [file join $reports utilization.rpt]
report_io -file [file join $reports io.rpt]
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

set bit [file join $root vivado_project hdmi_colorbar_720p60.runs impl_1 hdmi_colorbar_system_wrapper.bit]
if {![file exists $bit] || [file size $bit] == 0} {lappend failures BITSTREAM_MISSING}
set hardware [file join $root hardware]
file mkdir $hardware
set hwdef [file join $hardware hdmi_colorbar_system.hwdef]
set hdf [file join $hardware hdmi_colorbar_system.hdf]
write_hwdef -force -file $hwdef
set saved [pwd]
cd $hardware
write_sysdef -force -hwdef $hwdef -bitfile $bit -file $hdf
cd $saved
if {![file exists $hdf] || [file size $hdf] == 0} {lappend failures HDF_MISSING}

set metrics [open [file join $reports build_metrics.txt] w]
puts $metrics "MODE=CEA-861_1280x720p60\nPIXEL_CLOCK_HZ=74250000\nSERIAL_CLOCK_HZ=371250000"
puts $metrics "H=1280/110/40/220 total=1650 positive=1"
puts $metrics "V=720/5/5/20 total=750 positive=1"
puts $metrics "SYNTH_STATUS=$synth_status\nIMPL_STATUS=$impl_status\nWNS=$wns\nWHS=$whs\nDRC_ERROR_COUNT=$drc_errors"
puts $metrics "BITSTREAM=$bit\nHDF=$hdf"
close $metrics

if {[llength $failures]} {error "HDMI_720P60_BUILD_GATE_FAIL [join $failures {; }]"}
puts "HDMI_720P60_TIMING_PASS WNS=$wns WHS=$whs"
puts "HDMI_720P60_DRC_PASS errors=$drc_errors"
puts "HDMI_720P60_BUILD_PASS bit=$bit hdf=$hdf"
close_project
