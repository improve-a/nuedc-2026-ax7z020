if {![info exists ::env(M5M7_REPO_ROOT)] || ![info exists ::env(M5M7_FFT_SIM_ROOT)]} {error "required env missing"}
set repo [file normalize $::env(M5M7_REPO_ROOT)]
set out [file normalize $::env(M5M7_FFT_SIM_ROOT)]
set m57 [file join $repo work 05_m5_m7_combined]
file mkdir $out
create_project -force m5m7_fft_actual [file join $out project] -part xc7z020clg400-2
source [file join $m57 ip fft_ip_config.tcl]
m5m7_create_fft_ip xfft_m5m7
generate_target all [get_ips xfft_m5m7]
add_files -fileset sources_1 [file join $m57 rtl m6_fft_wrapper.sv]
add_files -fileset sim_1 [file join $m57 tb tb_xfft_actual.sv]
set_property top tb_xfft_actual [get_filesets sim_1]
set_property xsim.simulate.runtime {1ms} [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
launch_simulation
close_sim
puts "M5M7_FFT_ACTUAL_SIM_TCL_PASS"
exit 0
