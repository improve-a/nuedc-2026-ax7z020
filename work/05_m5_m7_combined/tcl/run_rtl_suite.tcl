if {![info exists ::env(M5M7_REPO_ROOT)] || ![info exists ::env(M5M7_SIM_ROOT)] || ![info exists ::env(M5M7_SUITE)]} {
    error "M5M7_REPO_ROOT, M5M7_SIM_ROOT and M5M7_SUITE are required"
}
set repo [file normalize $::env(M5M7_REPO_ROOT)]
set out [file normalize $::env(M5M7_SIM_ROOT)]
set suite $::env(M5M7_SUITE)
set m57 [file join $repo work 05_m5_m7_combined]
set vectors [file join $m57 vectors]
file mkdir $out
create_project -force m5m7_${suite}_sim [file join $out project] -part xc7z020clg400-2

set common [list [file join $m57 rtl m5m7_round_sat.sv]]
if {$suite eq "core"} {
    set rtl [concat $common [list \
        [file join $m57 rtl m5m7_nco.sv] \
        [file join $m57 rtl m5_iq_mixer.sv] \
        [file join $m57 rtl m5_stream_bypass.sv] \
        [file join $m57 rtl m5_decimator_wrapper.sv]]]
    set tb [file join $m57 tb tb_m5m7_core.sv]
    set sentinel M5M7_CORE_RTL_PASS
} elseif {$suite eq "fft"} {
    set rtl [concat $common [list \
        [file join $m57 rtl m6_window_wrapper.sv] \
        [file join $m57 rtl m6_fft_wrapper.sv] \
        [file join $m57 rtl m6_magnitude_squared.sv] \
        [file join $m57 rtl m6_peak_neighbor_capture.sv] \
        [file join $m57 tb xfft_m5m7_mock.sv]]]
    set tb [file join $m57 tb tb_m5m7_fft.sv]
    set sentinel M5M7_FFT_RTL_PASS
} elseif {$suite eq "io"} {
    set rtl [list \
        [file join $m57 rtl m4_to_m5_adapter.sv] \
        [file join $m57 rtl m5m7_config_bank.sv] \
        [file join $m57 rtl m5_stream_bypass.sv] \
        [file join $m57 rtl m7_result_record.sv] \
        [file join $m57 rtl m7_source_mux.sv] \
        [file join $m57 rtl m7_dac_formatter.sv]]
    set tb [file join $m57 tb tb_m5m7_io.sv]
    set sentinel M5M7_IO_RTL_PASS
} elseif {$suite eq "ddc"} {
    set rtl [concat $common [list \
        [file join $m57 rtl m5m7_nco.sv] \
        [file join $m57 rtl m5_iq_mixer.sv] \
        [file join $m57 rtl m5_decimator_wrapper.sv] \
        [file join $m57 integration m5_ddc_chain.sv]]]
    set tb [file join $m57 tb tb_m5m7_ddc.sv]
    set sentinel M5M7_DDC_RTL_PASS
} elseif {$suite eq "bypass"} {
    set rtl [concat $common [list \
        [file join $m57 rtl m4_to_m5_adapter.sv] \
        [file join $m57 rtl m5_stream_bypass.sv] \
        [file join $m57 rtl m6_window_wrapper.sv] \
        [file join $m57 rtl m6_fft_wrapper.sv] \
        [file join $m57 rtl m6_magnitude_squared.sv] \
        [file join $m57 rtl m6_peak_neighbor_capture.sv] \
        [file join $m57 rtl m7_result_record.sv] \
        [file join $m57 integration m5m7_bypass_measurement_chain.sv] \
        [file join $m57 tb xfft_m5m7_mock.sv]]]
    set tb [file join $m57 tb tb_m5m7_bypass_chain.sv]
    set sentinel M5M7_BYPASS_RTL_PASS
} else {
    error "unknown suite: $suite"
}
foreach source $rtl {
    if {![file exists $source]} {error "missing RTL: $source"}
}
if {![file exists $tb]} {error "missing TB: $tb"}
add_files -fileset sources_1 $rtl
add_files -fileset sim_1 $tb
set memory_files [list \
    [file join $vectors nco_sin_q15_256.hex] \
    [file join $vectors decim4_lpf_q17.hex] \
    [file join $vectors hann_q15_1024.hex]]
foreach memory_file $memory_files {
    if {![file exists $memory_file]} {error "missing memory initialization file: $memory_file"}
}
add_files -fileset sim_1 -norecurse $memory_files
set_property file_type {Memory Initialization Files} [get_files -of_objects [get_filesets sim_1] *.hex]
set_property top [file rootname [file tail $tb]] [get_filesets sim_1]
set_property xsim.simulate.runtime {500us} [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
launch_simulation
close_sim
puts "M5M7_RTL_SUITE_TCL_COMPLETE suite=$suite"
exit 0
