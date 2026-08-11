if {![info exists ::env(M5M7_REPO_ROOT)] || ![info exists ::env(M5M7_OOC_ROOT)] || ![info exists ::env(M5M7_OOC_TOP)]} {
    error "M5M7_REPO_ROOT, M5M7_OOC_ROOT and M5M7_OOC_TOP are required"
}
set repo [file normalize $::env(M5M7_REPO_ROOT)]
set out [file normalize $::env(M5M7_OOC_ROOT)]
set top $::env(M5M7_OOC_TOP)
set m57 [file join $repo work 05_m5_m7_combined]
file mkdir $out
create_project -force ${top}_ooc [file join $out project] -part xc7z020clg400-2
set rtl [list \
    [file join $m57 rtl m5m7_round_sat.sv] \
    [file join $m57 rtl m5m7_nco.sv] \
    [file join $m57 rtl m5_iq_mixer.sv] \
    [file join $m57 rtl m5_stream_bypass.sv] \
    [file join $m57 rtl m5_decimator_wrapper.sv] \
    [file join $m57 rtl m6_window_wrapper.sv] \
    [file join $m57 ip xfft_m5m7_stub.sv] \
    [file join $m57 rtl m6_fft_wrapper.sv] \
    [file join $m57 rtl m6_magnitude_squared.sv] \
    [file join $m57 rtl m6_peak_neighbor_capture.sv] \
    [file join $m57 rtl m7_result_record.sv] \
    [file join $m57 rtl m7_dac_formatter.sv] \
    [file join $m57 rtl m7_source_mux.sv] \
    [file join $m57 rtl m5m7_config_bank.sv] \
    [file join $m57 rtl m4_to_m5_adapter.sv]]
read_verilog -sv $rtl
set memory_files [list \
    [file join $m57 vectors nco_sin_q15_256.hex] \
    [file join $m57 vectors decim4_lpf_q17.hex] \
    [file join $m57 vectors hann_q15_1024.hex]]
foreach memory_file $memory_files {
    if {![file exists $memory_file]} {error "missing memory initialization file: $memory_file"}
}
add_files -norecurse $memory_files
set_property file_type {Memory Initialization Files} [get_files *.hex]
synth_design -top $top -part xc7z020clg400-2 -mode out_of_context -flatten_hierarchy rebuilt
if {[llength [get_ports -quiet clk]] == 1} {create_clock -name m5m7_clk -period 20.000 [get_ports clk]}
set reports [file join $out reports]
file mkdir $reports
report_utilization -file [file join $reports utilization.rpt]
report_timing_summary -delay_type min_max -max_paths 20 -file [file join $reports timing_summary.rpt]
report_drc -file [file join $reports drc.rpt]
write_checkpoint -force [file join $out ${top}_ooc.dcp]
set setup_paths [get_timing_paths -quiet -delay_type max -max_paths 1]
set hold_paths [get_timing_paths -quiet -delay_type min -max_paths 1]
set wns NA
set whs NA
if {[llength $setup_paths] > 0} {set wns [get_property SLACK [lindex $setup_paths 0]]}
if {[llength $hold_paths] > 0} {set whs [get_property SLACK [lindex $hold_paths 0]]}
set drc_errors [get_drc_violations -quiet -filter {SEVERITY == Error}]
set blackboxes [get_cells -quiet -hier -filter {IS_BLACKBOX == 1}]
puts "M5M7_OOC_TOP=$top"
puts "M5M7_OOC_WNS=$wns"
puts "M5M7_OOC_WHS=$whs"
puts "M5M7_OOC_DRC_ERRORS=[llength $drc_errors]"
puts "M5M7_OOC_BLACKBOXES=[llength $blackboxes]"
puts "M5M7_OOC_TOP_PASS"
exit 0
