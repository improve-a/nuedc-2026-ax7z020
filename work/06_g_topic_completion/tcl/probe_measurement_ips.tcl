set g [file normalize [file join [file dirname [info script]] ..]]
set out [file join $g generated ip_probe]
file delete -force $out
file mkdir $out
create_project -force g_ip_probe $out -part xc7z020clg400-2
create_ip -name fir_compiler -vendor xilinx.com -library ip -version 7.2 -module_name g_r20_fir
create_ip -name xfft -vendor xilinx.com -library ip -version 9.1 -module_name g_fft_8192
foreach ip {g_r20_fir g_fft_8192} {
    puts "G_IP_PROPERTIES_BEGIN $ip"
    foreach prop [lsort [list_property [get_ips $ip]]] {
        if {[string match CONFIG.* $prop]} {puts "$prop=[get_property $prop [get_ips $ip]]"}
    }
    puts "G_IP_PROPERTIES_END $ip"
}
foreach prop {CONFIG.Filter_Type CONFIG.DATA_Has_TLAST CONFIG.Output_Rounding_Mode CONFIG.Filter_Architecture} {
    puts "G_FIR_VALUES $prop=[list_property_value $prop [get_ips g_r20_fir]]"
}
foreach prop {CONFIG.implementation_options CONFIG.scaling_options CONFIG.output_ordering} {
    puts "G_FFT_VALUES $prop=[list_property_value $prop [get_ips g_fft_8192]]"
}
close_project
puts {G_IP_PROBE_PASS}
