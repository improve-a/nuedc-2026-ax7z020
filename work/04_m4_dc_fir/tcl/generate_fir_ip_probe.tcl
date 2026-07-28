if {![info exists ::env(M4_FIR_PROBE_ROOT)] || $::env(M4_FIR_PROBE_ROOT) eq ""} {
    error "M4_FIR_PROBE_ROOT required"
}
set m4 [file normalize [file join [file dirname [info script]] ..]]
set root [file normalize $::env(M4_FIR_PROBE_ROOT)]
file mkdir $root
create_project -force m4_fir_configured_probe [file join $root project] -part xc7z020clg400-2
source [file join $m4 generated fir_ip_config.tcl]
m4_create_fir_ip m4_fir_char
generate_target all [get_ips m4_fir_char]
set xci [get_files -of_objects [get_ips m4_fir_char]]
puts "M4_FIR_XCI=$xci"
foreach prop {CONFIG.Data_Width CONFIG.Coefficient_Width CONFIG.Coefficient_Fractional_Bits CONFIG.Output_Rounding_Mode CONFIG.Output_Width CONFIG.M_DATA_Has_TREADY CONFIG.Has_ACLKEN CONFIG.Has_ARESETn} {
    puts "$prop=[get_property $prop [get_ips m4_fir_char]]"
}
puts "M4_FIR_CONFIGURED_PROBE_PASS"
close_project
