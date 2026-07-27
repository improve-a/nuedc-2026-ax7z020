# Full M2 implementation and machine gates, Vivado 2019.1.
foreach name {M2_RUN_ID M2_BUILD_ROOT} {
    if {![info exists ::env($name)] || $::env($name) eq ""} { error "$name required" }
}
set run_root [file normalize $::env(M2_BUILD_ROOT)]
if {![file exists [file join $run_root .m2_generated_directory]]} { error "Unsafe M2 run directory" }
set xpr [file join $run_root vivado_project m2_dma_ddr.xpr]
if {![file exists $xpr]} { error "M2 project missing: $xpr" }

proc m2_worst_slack {delay_type} {
    set p [get_timing_paths -delay_type $delay_type -max_paths 1 -nworst 1]
    if {[llength $p] == 0} { return "N/A" }
    return [get_property SLACK [lindex $p 0]]
}
proc m2_tns {delay_type} {
    set total 0.0
    foreach p [get_timing_paths -delay_type $delay_type -max_paths 100000 -nworst 1 -slack_lesser_than 0.0] {
        set s [get_property SLACK $p]
        if {[string is double -strict $s] && $s < 0.0} { set total [expr {$total + $s}] }
    }
    return $total
}
proc m2_read {p} { set f [open $p r]; set t [read $f]; close $f; return $t }

open_project $xpr
open_bd_design [get_files */m2_system.bd]
validate_bd_design
save_bd_design
close_bd_design [current_bd_design]
set_property STEPS.PHYS_OPT_DESIGN.IS_ENABLED true [get_runs impl_1]
reset_run synth_1
launch_runs synth_1 -jobs 4
wait_on_run synth_1
set synth_status [get_property STATUS [get_runs synth_1]]
if {[string first "Complete" $synth_status] < 0} { error "Synthesis failed: $synth_status" }
puts "M2D_SYNTHESIS_PASS status=$synth_status"

launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
set impl_status [get_property STATUS [get_runs impl_1]]
if {[string first "Complete" $impl_status] < 0} { error "Implementation failed: $impl_status" }
open_run impl_1
set reports [file join $run_root reports]
file mkdir $reports
set timing [file join $reports timing_summary.rpt]
set drc [file join $reports drc.rpt]
set check [file join $reports check_timing.rpt]
report_timing_summary -delay_type min_max -max_paths 50 -report_unconstrained -file $timing
report_utilization -hierarchical -file [file join $reports utilization.rpt]
report_drc -file $drc
report_clocks -file [file join $reports clocks.rpt]
report_clock_interaction -file [file join $reports clock_interaction.rpt]
report_methodology -file [file join $reports methodology.rpt]
report_cdc -details -file [file join $reports cdc.rpt]
check_timing -verbose -file $check

set failures [list]
set wns [m2_worst_slack max]
set tns [m2_tns max]
set whs [m2_worst_slack min]
set ths [m2_tns min]
foreach {n v} [list WNS $wns TNS $tns WHS $whs THS $ths] {
    if {![string is double -strict $v]} { lappend failures "$n unavailable" } elseif {$v < 0.0} { lappend failures "$n=$v" }
}
set drc_text [m2_read $drc]
if {![regexp -nocase {Violations found:[ \t]+([0-9]+)} $drc_text -> drc_total]} {
    set drc_total N/A; set drc_errors N/A; lappend failures "DRC count unavailable"
} else {
    set drc_errors 0
    foreach line [split $drc_text "\n"] {
        if {[regexp -nocase {^\|[^|]*\|[ \t]*(Error|Critical Warning)[ \t]*\|.*\|[ \t]*([0-9]+)[ \t]*\|[ \t]*$} $line -> sev count]} { incr drc_errors $count }
    }
    if {$drc_errors != 0} { lappend failures "DRC errors=$drc_errors" }
}
set check_text [m2_read $check]
set unconstrained N/A
if {[regexp -nocase {There are[ \t]+([0-9]+)[ \t]+pins that are not constrained for maximum delay\.} $check_text -> unconstrained]} {
    if {$unconstrained != 0} { lappend failures "unconstrained pins=$unconstrained" }
} else { lappend failures "unconstrained count unavailable" }
set noclock N/A
if {[regexp -nocase {There are[ \t]+([0-9]+)[ \t]+register/latch pins with no clock\.} $check_text -> noclock]} {
    if {$noclock != 0} { lappend failures "no-clock registers=$noclock" }
} else { lappend failures "no-clock count unavailable" }

set critical [list]
set related 0
foreach r [get_runs] {
    set log [file join [get_property DIRECTORY $r] runme.log]
    if {[file exists $log]} {
        set f [open $log r]
        while {[gets $f line] >= 0} {
            if {[regexp {^CRITICAL WARNING:} $line]} {
                lappend critical "$log:$line"
                if {[regexp -nocase {(timing|drc|constraint|clock|reset|unconstrained|multiple driver)} $line]} { incr related }
            }
        }
        close $f
    }
}
set cf [open [file join $reports critical_warnings.rpt] w]
puts $cf "CRITICAL_WARNING_COUNT=[llength $critical]"
puts $cf "RELATED_CRITICAL_WARNING_COUNT=$related"
foreach line $critical { puts $cf $line }
close $cf
if {$related != 0} { lappend failures "related critical warnings=$related" }

set bit [file join $run_root vivado_project m2_dma_ddr.runs impl_1 m2_system_wrapper.bit]
if {![file exists $bit] || [file size $bit] == 0} { lappend failures "bitstream missing/empty" }
set mf [open [file join $reports build_metrics.txt] w]
puts $mf "SYNTH_STATUS=$synth_status\nIMPL_STATUS=$impl_status\nWNS=$wns\nTNS=$tns\nWHS=$whs\nTHS=$ths"
puts $mf "DRC_TOTAL=$drc_total\nDRC_ERROR_COUNT=$drc_errors\nUNCONSTRAINED=$unconstrained\nNO_CLOCK=$noclock"
puts $mf "RELATED_CRITICAL_WARNING_COUNT=$related\nBITSTREAM=$bit"
close $mf
if {[llength $failures]} { error "M2D_GATE_FAIL: [join $failures {; }]" }
puts "M2D_IMPLEMENTATION_PASS"
puts "M2D_TIMING_PASS WNS=$wns TNS=$tns"
puts "M2D_DRC_PASS"
puts "M2D_BITSTREAM_PASS $bit"
close_project
