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
set cdc [file join $reports cdc.rpt]
set io [file join $reports io.rpt]
set methodology [file join $reports methodology.rpt]
set dac_max [file join $reports dac1_output_max.rpt]
set dac_min [file join $reports dac1_output_min.rpt]
report_cdc -details -file $cdc
report_drc -file $drc
report_io -file $io
report_clocks -file [file join $reports clocks.rpt]
report_utilization -hierarchical -file [file join $reports utilization.rpt]
report_exceptions -file [file join $reports exceptions.rpt]
report_methodology -file $methodology
check_timing -verbose -file $check
report_timing -delay_type max -max_paths 14 -to [get_ports {dac1_data_o[*]}] -file $dac_max
report_timing -delay_type min -max_paths 14 -to [get_ports {dac1_data_o[*]}] -file $dac_min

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
set cdc_text [read_text $cdc]
set cdc_safe [regexp {All paths are Safely Timed} $cdc_text]
if {!$cdc_safe || [regexp -nocase {Unsafe|Unknown} $cdc_text]} {lappend failures "CDC report not safely timed"}
set check_text [read_text $check]
set unconstrained N/A
if {[regexp -nocase {There are[ \t]+([0-9]+)[ \t]+pins that are not constrained for maximum delay\.} $check_text -> unconstrained]} {
    if {$unconstrained != 0} {lappend failures "unconstrained pins=$unconstrained"}
} else {lappend failures "unconstrained count unavailable"}
set noclock N/A
if {[regexp -nocase {There are[ \t]+([0-9]+)[ \t]+register/latch pins with no clock\.} $check_text -> noclock]} {
    if {$noclock != 0} {lappend failures "no-clock registers=$noclock"}
} else {lappend failures "no-clock count unavailable"}

set dac_ports [get_ports {dac1_data_o[*] dac1_clk_o dac1_wrt_o dac2_data_o[*] dac2_clk_o dac2_wrt_o}]
if {[llength $dac_ports] != 32} {lappend failures "J20 port count=[llength $dac_ports] expected=32"}
set package_pins [list]
foreach port $dac_ports {
    if {[get_property IOSTANDARD $port] ne "LVCMOS33"} {lappend failures "J20 IOSTANDARD $port=[get_property IOSTANDARD $port]"}
    set package_pin [get_package_pins -quiet -of_objects $port]
    if {[llength $package_pin] != 1} {lappend failures "J20 package pin missing $port"} else {
        lappend package_pins $package_pin
        set bank [get_iobanks -quiet -of_objects $package_pin]
        if {[llength $bank] != 1 || "$bank" ne "34"} {lappend failures "J20 bank $port=$bank expected=34"}
    }
}
if {[llength [lsort -unique $package_pins]] != 32} {lappend failures "J20 package pins are not unique"}

foreach clock_name {dac1_forward_port_clk dac2_forward_port_clk} {
    set clock_object [get_clocks -quiet $clock_name]
    if {[llength $clock_object] != 1} {lappend failures "generated clock missing $clock_name"} elseif {[get_property PERIOD $clock_object] != 20.000} {
        lappend failures "generated clock period $clock_name=[get_property PERIOD $clock_object]"
    }
}
set dac1_regs [get_cells -quiet -hier -filter {NAME =~ *u_dac_interface/dac1_data_q_reg*}]
set dac1_iob_bels [list]
foreach reg $dac1_regs {
    set bel [get_bels -quiet -of_objects $reg]
    if {[string match *OLOGIC* "$bel"]} {lappend dac1_iob_bels $bel}
}
set dac1_iob_count [llength [lsort -unique $dac1_iob_bels]]
if {$dac1_iob_count != 14} {
    lappend failures "DAC1 unique OLOGIC BEL count=$dac1_iob_count expected=14 (query candidates=[llength $dac1_regs])"
}
set dac_source_dsp_count 0
foreach dsp [get_cells -quiet -hier -filter {REF_NAME =~ DSP48*}] {
    if {[string match *u_dac_source* "$dsp"]} {incr dac_source_dsp_count}
}
if {$dac_source_dsp_count != 0} {
    lappend failures "DAC source DSP48 count=$dac_source_dsp_count expected=0"
}
set dac_max_text [read_text $dac_max]
set dac_min_text [read_text $dac_min]
set dac_max_delay_count [regexp -all {Output Delay:[ \t]+2\.500ns} $dac_max_text]
set dac_min_delay_count [regexp -all {Output Delay:[ \t]+-2\.000ns} $dac_min_text]
if {$dac_max_delay_count != 14 || $dac_min_delay_count != 14} {
    lappend failures "DAC1 output delay coverage max=$dac_max_delay_count min=$dac_min_delay_count expected=14"
}
set methodology_text [read_text $methodology]
set methodology_expected [expr {[regexp {Violations found:[ \t]+21} $methodology_text] &&
    [regexp {LUTAR-1[ \t]+\| Warning[ \t]+\| LUT drives async reset alert[ \t]+\| 5} $methodology_text] &&
    [regexp {TIMING-18[ \t]+\| Warning[ \t]+\| Missing input or output delay[ \t]+\| 16} $methodology_text]}]
if {!$methodology_expected} {lappend failures "methodology differs from 5 inherited LUTAR-1 plus 16 documented TIMING-18"}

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
puts $metrics "CDC_SAFE=$cdc_safe\nJ20_PORT_COUNT=[llength $dac_ports]\nDAC1_IOB_QUERY_CANDIDATES=[llength $dac1_regs]\nDAC1_IOB_COUNT=$dac1_iob_count"
puts $metrics "DAC_SOURCE_DSP48_COUNT=$dac_source_dsp_count"
puts $metrics "DAC1_OUTPUT_DELAY_MAX_COUNT=$dac_max_delay_count\nDAC1_OUTPUT_DELAY_MIN_COUNT=$dac_min_delay_count"
puts $metrics "METHODOLOGY_EXPECTED=$methodology_expected\nMETHODOLOGY_LUTAR1_INHERITED=5\nMETHODOLOGY_TIMING18_DOCUMENTED=16"
puts $metrics "METHODOLOGY_TIMING18_DAC_DATA=14\nMETHODOLOGY_TIMING18_FORWARD_WRT=2"
puts $metrics "BITSTREAM=$bit\nHDF=$hdf"
close $metrics
if {[llength $failures]} {error "M3_IMPLEMENTATION_GATE_FAIL [join $failures {; }]"}
puts "M3_IMPLEMENTATION_PASS"
puts "M3_TIMING_PASS WNS=$wns TNS=$tns WHS=$whs THS=$ths"
puts "M3_DRC_PASS errors=$drc_errors"
puts "M3_CONSTRAINT_PASS unconstrained=$unconstrained noclock=$noclock"
puts "M3_CDC_PASS all_paths_safely_timed=$cdc_safe"
puts "M3_AN9767_IO_PASS ports=[llength $dac_ports] bank=34 iostandard=LVCMOS33"
puts "M3_AN9767_IOB_PASS dac1_iob_registers=$dac1_iob_count"
puts "M3_AN9767_FABRIC_DSP_PASS dsp48_count=$dac_source_dsp_count"
puts "M3_AN9767_OUTPUT_DELAY_PASS max=$dac_max_delay_count min=$dac_min_delay_count"
puts "M3_METHODOLOGY_AUDIT_PASS inherited_lutar1=5 documented_timing18=16"
puts "M3_BITSTREAM_HDF_PASS bit=$bit hdf=$hdf"
close_project
