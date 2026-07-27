if {![info exists ::env(M3_BUILD_ROOT)] || $::env(M3_BUILD_ROOT) eq ""} {error "M3_BUILD_ROOT required"}
set root [file normalize $::env(M3_BUILD_ROOT)]
if {![file exists [file join $root .m3_generated_full]]} {error "unsafe M3 build root"}
set xpr [file join $root vivado_project m3_an9238_acquisition.xpr]
if {![file exists $xpr]} {error "M3 project missing $xpr"}

proc worst_slack {type} {
    set paths [get_timing_paths -delay_type $type -max_paths 1 -nworst 1]
    if {[llength $paths] == 0} {return N/A}
    return [get_property SLACK [lindex $paths 0]]
}
proc total_negative_slack {type} {
    set total 0.0
    foreach p [get_timing_paths -delay_type $type -max_paths 100000 -nworst 1 -slack_lesser_than 0.0] {
        set s [get_property SLACK $p]
        if {[string is double -strict $s] && $s < 0.0} {set total [expr {$total+$s}]}
    }
    return $total
}
proc read_text {path} {set f [open $path r];set t [read $f];close $f;return $t}

open_project $xpr
open_bd_design [get_files */m3_system.bd]
validate_bd_design
save_bd_design
close_bd_design [current_bd_design]
set_property STEPS.PHYS_OPT_DESIGN.IS_ENABLED true [get_runs impl_1]
reset_run synth_1
launch_runs synth_1 -jobs 4
wait_on_run synth_1
set synth_status [get_property STATUS [get_runs synth_1]]
if {[string first "Complete" $synth_status] < 0} {error "M3 synthesis failed $synth_status"}
puts "M3_FULL_SYNTH_PASS status=$synth_status"
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
set impl_status [get_property STATUS [get_runs impl_1]]
if {[string first "Complete" $impl_status] < 0} {error "M3 implementation failed $impl_status"}
open_run impl_1
set reports [file join $root reports]
file mkdir $reports
set timing [file join $reports timing_summary.rpt]
set drc [file join $reports drc.rpt]
set check [file join $reports check_timing.rpt]
report_timing_summary -delay_type min_max -max_paths 100 -report_unconstrained -file $timing
report_timing -delay_type min_max -max_paths 100 -file [file join $reports timing_paths.rpt]
report_clock_interaction -file [file join $reports clock_interaction.rpt]
report_cdc -details -file [file join $reports cdc.rpt]
report_drc -file $drc
report_io -file [file join $reports io.rpt]
report_utilization -hierarchical -file [file join $reports utilization.rpt]
report_exceptions -file [file join $reports exceptions.rpt]
report_methodology -file [file join $reports methodology.rpt]
check_timing -verbose -file $check

set failures [list]
set wns [worst_slack max]
set tns [total_negative_slack max]
set whs [worst_slack min]
set ths [total_negative_slack min]
foreach {name value} [list WNS $wns TNS $tns WHS $whs THS $ths] {
    if {![string is double -strict $value]} {lappend failures "$name unavailable"} elseif {$value < 0.0} {lappend failures "$name=$value"}
}
set drc_errors [llength [get_drc_violations -quiet -filter {SEVERITY == Error}]]
if {$drc_errors != 0} {lappend failures "DRC errors=$drc_errors"}
set check_text [read_text $check]
set unconstrained N/A
if {[regexp -nocase {There are[ \t]+([0-9]+)[ \t]+pins that are not constrained for maximum delay\.} $check_text -> unconstrained]} {
    if {$unconstrained != 0} {lappend failures "unconstrained pins=$unconstrained"}
} else {lappend failures "unconstrained count unavailable"}
set noclock N/A
if {[regexp -nocase {There are[ \t]+([0-9]+)[ \t]+register/latch pins with no clock\.} $check_text -> noclock]} {
    if {$noclock != 0} {lappend failures "no-clock registers=$noclock"}
} else {lappend failures "no-clock count unavailable"}

set bit [file join $root vivado_project m3_an9238_acquisition.runs impl_1 m3_system_wrapper.bit]
if {![file exists $bit] || [file size $bit] == 0} {lappend failures "bitstream missing"}
set hardware [file join $root hardware]
file mkdir $hardware
set hwdef [file join $hardware m3_system.hwdef]
set hdf [file join $hardware m3_system.hdf]
set saved_pwd [pwd]
cd $hardware
write_hwdef -force -file $hwdef
write_sysdef -force -hwdef $hwdef -bitfile $bit -file $hdf
cd $saved_pwd
if {![file exists $hdf] || [file size $hdf] == 0} {lappend failures "HDF missing"}
set metrics [open [file join $reports build_metrics.txt] w]
puts $metrics "SYNTH_STATUS=$synth_status\nIMPL_STATUS=$impl_status\nWNS=$wns\nTNS=$tns\nWHS=$whs\nTHS=$ths"
puts $metrics "DRC_ERROR_COUNT=$drc_errors\nUNCONSTRAINED=$unconstrained\nNO_CLOCK=$noclock"
puts $metrics "BITSTREAM=$bit\nHDF=$hdf"
close $metrics
if {[llength $failures]} {error "M3_IMPLEMENTATION_GATE_FAIL [join $failures {; }]"}
puts "M3_IMPLEMENTATION_PASS"
puts "M3_TIMING_PASS WNS=$wns TNS=$tns WHS=$whs THS=$ths"
puts "M3_DRC_PASS errors=$drc_errors"
puts "M3_CONSTRAINT_PASS unconstrained=$unconstrained noclock=$noclock"
puts "M3_BITSTREAM_HDF_PASS bit=$bit hdf=$hdf"
close_project
