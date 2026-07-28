if {![info exists ::env(M4_FIR_PROBE_ROOT)] || $::env(M4_FIR_PROBE_ROOT) eq ""} {
    error "M4_FIR_PROBE_ROOT required"
}
set root [file normalize $::env(M4_FIR_PROBE_ROOT)]
file mkdir $root
create_project -force m4_fir_probe [file join $root project] -part xc7z020clg400-2
create_ip -name fir_compiler -vendor xilinx.com -library ip -module_name m4_fir_char
report_property [get_ips m4_fir_char]
puts "M4_FIR_PROPERTY_PROBE_PASS"
close_project
