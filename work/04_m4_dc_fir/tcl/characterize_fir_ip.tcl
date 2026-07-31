if {![info exists ::env(M4_FIR_CHAR_ROOT)] || $::env(M4_FIR_CHAR_ROOT) eq ""} {
    error "M4_FIR_CHAR_ROOT required"
}
if {![info exists ::env(M4_FIR_CHAR_REPORT)] || $::env(M4_FIR_CHAR_REPORT) eq ""} {
    error "M4_FIR_CHAR_REPORT required"
}
set m4 [file normalize [file join [file dirname [info script]] ..]]
set root [file normalize $::env(M4_FIR_CHAR_ROOT)]
set report_path [file normalize $::env(M4_FIR_CHAR_REPORT)]
file mkdir $root
file mkdir [file dirname $report_path]
set project_path [file join $root project m4_fir_characterization.xpr]
if {[file exists $project_path]} {
    open_project $project_path
} else {
    create_project -force m4_fir_characterization [file join $root project] -part xc7z020clg400-2
    set_property target_language Verilog [current_project]
    set_property simulator_language Mixed [current_project]
    source [file join $m4 generated fir_ip_config.tcl]
    m4_create_fir_ip m4_fir_char
    generate_target all [get_ips m4_fir_char]
    add_files -fileset sim_1 -norecurse [file join $m4 tb fir_ip_characterization_tb.sv]
}
set_property top fir_ip_characterization_tb [get_filesets sim_1]
set report_arg [string map {\\ /} $report_path]
set_property -dict [list xsim.simulate.xsim.more_options "-testplusarg REPORT_PATH=$report_arg"] [get_filesets sim_1]
set_property xsim.simulate.runtime {all} [get_filesets sim_1]
update_compile_order -fileset sim_1
launch_simulation -simset sim_1 -mode behavioral
close_sim
if {![file exists $report_path]} {
    error "FIR characterization report missing: $report_path"
}
set fd [open $report_path r]
set report_text [read $fd]
close $fd
foreach required {
    {STALL_STABILITY_PASS=1}
    {NO_LOSS_DUPLICATION_PASS=1}
    {FIR_IP_FLOW_CONTROL_CHARACTERIZED=1}
    {FIR_INPUT_WIDTH=17}
    {FIR_OUTPUT_WIDTH=35}
    {INPUT_TREADY_PRESENT=1}
    {OUTPUT_TREADY_PRESENT=1}
} {
    if {[string first $required $report_text] < 0} {
        error "FIR characterization missing PASS: $required"
    }
}
foreach {prop expected} {
    CONFIG.Data_Width 17
    CONFIG.Coefficient_Width 18
    CONFIG.Output_Rounding_Mode Full_Precision
    CONFIG.Output_Width 35
    CONFIG.M_DATA_Has_TREADY true
    CONFIG.Has_ACLKEN false
    CONFIG.Has_ARESETn true
} {
    set actual [get_property $prop [get_ips m4_fir_char]]
    if {$actual ne $expected} {error "$prop expected=$expected actual=$actual"}
}
puts "FIR_IP_FLOW_CONTROL_CHARACTERIZED"
puts "M4_FIR_CHARACTERIZATION_PASS"
close_project
