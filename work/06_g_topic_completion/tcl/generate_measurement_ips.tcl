set g [file normalize [file join [file dirname [info script]] ..]]
set root [expr {[info exists ::env(G_BUILD_ROOT)] ? [file normalize $::env(G_BUILD_ROOT)] : [file join $g generated ip_build]}]
file mkdir $root
create_project -force g_measurement_ips [file join $root project] -part xc7z020clg400-2
source [file join $g coeffs g_r20_q17_vector.tcl]

create_ip -name fir_compiler -vendor xilinx.com -library ip -version 7.2 -module_name g_r20_fir
set_property -dict [list \
    CONFIG.ACLK_INTF.FREQ_HZ {50000000} \
    CONFIG.Clock_Frequency {50.0} \
    CONFIG.Sample_Frequency {50.0} \
    CONFIG.Filter_Type {Decimation} \
    CONFIG.Rate_Change_Type {Integer} \
    CONFIG.Decimation_Rate {20} \
    CONFIG.Number_Channels {1} \
    CONFIG.Data_Sign {Signed} \
    CONFIG.Data_Width {18} \
    CONFIG.Data_Fractional_Bits {0} \
    CONFIG.CoefficientSource {Vector} \
    CONFIG.Coefficient_Sign {Signed} \
    CONFIG.Coefficient_Width {18} \
    CONFIG.CoefficientVector $::g_r20_coeff_vector \
    CONFIG.Coefficient_Structure {Symmetric} \
    CONFIG.Quantization {Integer_Coefficients} \
    CONFIG.Output_Rounding_Mode {Full_Precision} \
    CONFIG.Optimization_Goal {Area} \
    CONFIG.Has_ARESETn {true} \
    CONFIG.M_DATA_Has_TREADY {true} \
    CONFIG.S_DATA_Has_FIFO {true} \
    CONFIG.DATA_Has_TLAST {Packet_Framing} \
    CONFIG.Reset_Data_Vector {true}] [get_ips g_r20_fir]

create_ip -name xfft -vendor xilinx.com -library ip -version 9.1 -module_name g_fft_8192
set_property -dict [list \
    CONFIG.ACLK_INTF.FREQ_HZ {50000000} \
    CONFIG.transform_length {8192} \
    CONFIG.implementation_options {radix_4_burst_io} \
    CONFIG.input_width {24} \
    CONFIG.phase_factor_width {24} \
    CONFIG.scaling_options {block_floating_point} \
    CONFIG.rounding_modes {convergent_rounding} \
    CONFIG.output_ordering {natural_order} \
    CONFIG.throttle_scheme {nonrealtime} \
    CONFIG.target_clock_frequency {50} \
    CONFIG.xk_index {false} \
    CONFIG.aresetn {true}] [get_ips g_fft_8192]

foreach ip {g_r20_fir g_fft_8192} {generate_target all [get_ips $ip]}
foreach ip {g_r20_fir g_fft_8192} {create_ip_run [get_ips $ip]}
set runs [get_runs *_synth_1]
launch_runs $runs -jobs 4
foreach run $runs {
    wait_on_run $run
    set status [get_property STATUS $run]
    if {[string first {Complete} $status] < 0} {error "G IP synthesis failed run=$run status=$status"}
    puts "G_IP_SYNTH_PASS run=$run status=$status"
}
set report [open [file join $root g_measurement_ip_properties.txt] w]
foreach ip {g_r20_fir g_fft_8192} {
    puts $report "IP=$ip"
    foreach prop [lsort [list_property [get_ips $ip]]] {
        if {[string match CONFIG.* $prop]} {puts $report "$prop=[get_property $prop [get_ips $ip]]"}
    }
    set dcp [get_property IP_OUTPUT_DIR [get_ips $ip]]
    puts $report "IP_OUTPUT_DIR=$dcp"
}
close $report
puts {G_MEASUREMENT_IP_GENERATION_PASS}
close_project
