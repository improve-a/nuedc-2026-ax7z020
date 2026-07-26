# Vivado 2019.1 batch Tcl. Requires environment variable M0_RUN_ID.
if {![info exists ::env(M0_RUN_ID)] || $::env(M0_RUN_ID) eq ""} { error "M0_RUN_ID is required" }
set run_id $::env(M0_RUN_ID)
set m0_root [file normalize [file join [file dirname [info script]] ..]]
set run_root [file join $m0_root build runs $run_id]
if {![file exists [file join $run_root .m0_generated_directory]]} { error "Unsafe or missing M0 run directory: $run_root" }
set xpr [file join $run_root vivado_project m0_base.xpr]
if {![file exists $xpr]} { error "M0 project does not exist: $xpr" }

proc m0_read_text {path} {
    set fh [open $path r]
    set text [read $fh]
    close $fh
    return $text
}

proc m0_worst_slack {delay_type} {
    set paths [get_timing_paths -delay_type $delay_type -max_paths 1 -nworst 1]
    if {[llength $paths] == 0} { return "N/A" }
    return [get_property SLACK [lindex $paths 0]]
}

proc m0_total_negative_slack {delay_type} {
    set total 0.0
    set paths [get_timing_paths -delay_type $delay_type -max_paths 100000 -nworst 1 -slack_lesser_than 0.0]
    foreach path $paths {
        set slack [get_property SLACK $path]
        if {[string is double -strict $slack] && $slack < 0.0} {
            set total [expr {$total + $slack}]
        }
    }
    return $total
}

proc m0_metric_value {value} {
    if {[string is double -strict $value]} { return [format "%.3f" $value] }
    return $value
}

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
set timing_report [file join $report_dir timing_summary.rpt]
set drc_report [file join $report_dir drc.rpt]
set check_timing_report [file join $report_dir check_timing.rpt]
report_timing_summary -delay_type min_max -max_paths 20 -report_unconstrained -file $timing_report
report_clocks -file [file join $report_dir clocks.rpt]
report_utilization -hierarchical -file [file join $report_dir utilization.rpt]
report_drc -file $drc_report
report_cdc -details -file [file join $report_dir cdc.rpt]
check_timing -verbose -file $check_timing_report

set gate_failures [list]
set setup_wns [m0_worst_slack max]
set setup_tns [m0_total_negative_slack max]
set hold_whs [m0_worst_slack min]
set hold_ths [m0_total_negative_slack min]
foreach {metric_name metric_value} [list SETUP_WNS $setup_wns SETUP_TNS $setup_tns HOLD_WHS $hold_whs HOLD_THS $hold_ths] {
    if {![string is double -strict $metric_value]} {
        lappend gate_failures "$metric_name is unavailable"
    } elseif {$metric_value < 0.0} {
        lappend gate_failures "$metric_name=$metric_value"
    }
}

set drc_text [m0_read_text $drc_report]
if {![regexp -nocase {Violations found:[ \t]+([0-9]+)} $drc_text -> drc_total_count]} {
    set drc_total_count "N/A"
    set drc_error_count "N/A"
    lappend gate_failures "DRC_ERROR_COUNT is unavailable"
} else {
    set drc_error_count 0
    foreach line [split $drc_text "\n"] {
        if {[regexp -nocase {^\|[^|]*\|[ \t]*(Error|Critical Warning)[ \t]*\|.*\|[ \t]*([0-9]+)[ \t]*\|[ \t]*$} $line -> severity violation_count]} {
            incr drc_error_count $violation_count
        }
    }
    if {$drc_error_count != 0} { lappend gate_failures "DRC_ERROR_COUNT=$drc_error_count" }
}

set check_timing_text [m0_read_text $check_timing_report]
if {![regexp -nocase {There are[ \t]+([0-9]+)[ \t]+pins that are not constrained for maximum delay\.} $check_timing_text -> unconstrained_endpoint_count]} {
    set unconstrained_endpoint_count "N/A"
    lappend gate_failures "UNCONSTRAINED_ENDPOINT_COUNT is unavailable"
} elseif {$unconstrained_endpoint_count != 0} {
    lappend gate_failures "UNCONSTRAINED_ENDPOINT_COUNT=$unconstrained_endpoint_count"
}
if {![regexp -nocase {There are[ \t]+([0-9]+)[ \t]+register/latch pins with no clock\.} $check_timing_text -> no_clock_register_count]} {
    set no_clock_register_count "N/A"
    lappend gate_failures "NO_CLOCK_REGISTER_COUNT is unavailable"
} elseif {$no_clock_register_count != 0} {
    lappend gate_failures "NO_CLOCK_REGISTER_COUNT=$no_clock_register_count"
}

# Vivado 2019.1 launches synthesis/implementation in child processes, so their
# complete message sets are not reliably queryable from this parent batch Tcl.
# Archive exact CRITICAL WARNING severity lines and fail only categories that
# can invalidate timing, DRC, constraints, clocks, or reset behavior.
set critical_warnings [list]
set critical_related_count 0
foreach run_object [get_runs] {
    set run_log [file join [get_property DIRECTORY $run_object] runme.log]
    if {[file exists $run_log]} {
        set log_fh [open $run_log r]
        while {[gets $log_fh line] >= 0} {
            if {[regexp {^CRITICAL WARNING:} $line]} {
                lappend critical_warnings "$run_log:$line"
                if {[regexp -nocase {(timing|drc|constraint|clock|reset|unconstrained)} $line]} {
                    incr critical_related_count
                }
            }
        }
        close $log_fh
    }
}
set critical_report [file join $report_dir critical_warnings.rpt]
set critical_fh [open $critical_report w]
puts $critical_fh "CRITICAL_WARNING_COUNT=[llength $critical_warnings]"
puts $critical_fh "RELATED_CRITICAL_WARNING_COUNT=$critical_related_count"
foreach line $critical_warnings { puts $critical_fh $line }
close $critical_fh
if {$critical_related_count != 0} {
    lappend gate_failures "RELATED_CRITICAL_WARNING_COUNT=$critical_related_count"
}

set bitfile [file join $run_root vivado_project m0_base.runs impl_1 m0_system_wrapper.bit]
set bitstream_exists [file exists $bitfile]
if {!$bitstream_exists} { lappend gate_failures "Bitstream file not found: $bitfile" }
set fh [open [file join $report_dir build_metrics.txt] w]
puts $fh "SYNTH_STATUS=$synth_status"
puts $fh "IMPL_STATUS=$impl_status"
puts $fh "SETUP_WNS=[m0_metric_value $setup_wns]"
puts $fh "SETUP_TNS=[m0_metric_value $setup_tns]"
puts $fh "HOLD_WHS=[m0_metric_value $hold_whs]"
puts $fh "HOLD_THS=[m0_metric_value $hold_ths]"
puts $fh "DRC_TOTAL_COUNT=$drc_total_count"
puts $fh "DRC_ERROR_COUNT=$drc_error_count"
puts $fh "UNCONSTRAINED_ENDPOINT_COUNT=$unconstrained_endpoint_count"
puts $fh "NO_CLOCK_REGISTER_COUNT=$no_clock_register_count"
puts $fh "CRITICAL_WARNING_COUNT=[llength $critical_warnings]"
puts $fh "RELATED_CRITICAL_WARNING_COUNT=$critical_related_count"
puts $fh "BITSTREAM=$bitfile"
puts $fh "BITSTREAM_EXISTS=$bitstream_exists"
close $fh

if {[llength $gate_failures] != 0} {
    error "IMPLEMENTATION_GATE_FAIL: [join $gate_failures {; }]"
}
puts "IMPLEMENTATION_PASS"
puts "BITSTREAM_PASS $bitfile"
close_project
