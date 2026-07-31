if {![info exists ::env(M5M7_FFT_IP_ROOT)]} {error "M5M7_FFT_IP_ROOT is required"}
set out [file normalize $::env(M5M7_FFT_IP_ROOT)]
file mkdir $out
create_project -force m5m7_fft_ip [file join $out project] -part xc7z020clg400-2
set m57 [file dirname [file dirname [file normalize [info script]]]]
source [file join $m57 ip fft_ip_config.tcl]
m5m7_create_fft_ip xfft_m5m7
generate_target all [get_ips xfft_m5m7]
set_property generate_synth_checkpoint true [get_files xfft_m5m7.xci]
synth_ip [get_ips xfft_m5m7]
set xci [get_files xfft_m5m7.xci]
puts "M5M7_FFT_XCI=$xci"
set dcp [file join [file dirname $xci] xfft_m5m7.dcp]
if {![file exists $dcp]} {error "FFT DCP missing: $dcp"}
open_checkpoint $dcp
foreach port_name {s_axis_config_tdata s_axis_data_tdata m_axis_data_tdata m_axis_data_tuser} {
    set port_bits [get_ports -quiet ${port_name}\[*\]]
    if {[llength $port_bits] == 0} {set port_bits [get_ports -quiet $port_name]}
    set width [llength $port_bits]
    if {$width == 0} {error "FFT port missing: $port_name; available=[get_ports]"}
    puts "M5M7_FFT_PORT $port_name $width"
}
close_design
puts "M5M7_FFT_CONFIG_BEGIN"
foreach property [lsort [list_property [get_ips xfft_m5m7]]] {
    if {[string match "CONFIG.*" $property]} {
        puts "$property=[get_property $property [get_ips xfft_m5m7]]"
    }
}
puts "M5M7_FFT_CONFIG_END"
puts "M5M7_FFT_IP_GENERATION_PASS"
exit 0
