set run_id $::env(M1_RUN_ID)
set root [file normalize [file join [file dirname [info script]] ..]]
set run_root [file join $root build runs $run_id]
if {![file exists [file join $run_root .m1_generated_directory]]} {error "unsafe M1-G run root"}
set synth_dir [file join $run_root synth]
file mkdir $synth_dir
read_verilog -sv [file join $root rtl m1_axis_source_pkg.sv]
read_verilog -sv [file join $root rtl m1_pattern_engine.sv]
read_verilog -sv [file join $root rtl m1_packet_source.sv]
read_verilog -sv [file join $root rtl m1_status_error.sv]
read_verilog -sv [file join $root rtl m1_top.sv]
synth_design -top m1_top -part xc7z020clg400-2 -mode out_of_context
if {[llength [get_cells -hier -filter {REF_NAME == m1_pattern_engine}]] != 1} {error "pattern hierarchy missing or duplicated"}
if {[llength [get_cells -hier -filter {REF_NAME == m1_status_error}]] != 1} {error "status hierarchy missing or duplicated"}
if {[llength [get_ports shadow_config_version_i]] != 32 || [llength [get_ports active_config_version_o]] != 32} {error "formal version buses missing or truncated"}
if {[llength [get_ports -quiet -regexp {.*(test|inject|fault|debug).*}]] != 0} {error "formal test/debug backdoor detected"}
set active_regs [get_cells -quiet -hier -regexp {.*active_config_q_reg.*}]
if {[llength $active_regs] == 0} {error "active configuration owner optimized away"}
set run_regs [get_cells -quiet -hier -regexp {.*run_config_q_reg.*}]
if {[llength $run_regs] != 0} {error "parallel run_config owner detected"}
create_clock -name m1_analysis_clk -period 10.000 [get_ports clk]
report_utilization -hierarchical -file [file join $synth_dir m1_utilization.rpt]
report_timing_summary -delay_type max -max_paths 10 -file [file join $synth_dir m1_timing_summary.rpt]
report_drc -file [file join $synth_dir m1_drc.rpt]
write_checkpoint -force [file join $synth_dir m1_top_synth.dcp]
set fd [open [file join $synth_dir m1g_synthesis.pass] w]
puts $fd PASS
close $fd
puts "M1G_SYNTH01_FORMAL_TOP_PASS"
puts "M1_SYNTHESIS_PASS"
