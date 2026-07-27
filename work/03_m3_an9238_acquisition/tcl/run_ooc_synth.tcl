if {![info exists ::env(M3_OOC_ROOT)] || $::env(M3_OOC_ROOT) eq ""} { error "M3_OOC_ROOT required" }
set m3 [file normalize [file join [file dirname [info script]] ..]]
set out [file normalize $::env(M3_OOC_ROOT)]
if {![file exists [file join $out .m3_generated_ooc]]} { error "unsafe M3 OOC root $out" }
set rtl [list \
    [file join $m3 rtl m3_pkg.sv] \
    [file join $m3 rtl adc_reset_sync.sv] \
    [file join $m3 rtl cdc_toggle_sync.sv] \
    [file join $m3 rtl cdc_snapshot.sv] \
    [file join $m3 rtl adc_clocking.sv] \
    [file join $m3 rtl an9767_ctrl_cdc.sv] \
    [file join $m3 rtl an9767_test_source.sv] \
    [file join $m3 rtl an9767_dac1_interface.sv] \
    [file join $m3 rtl adc_test_source.sv] \
    [file join $m3 rtl adc_input_capture.sv] \
    [file join $m3 rtl adc_async_fifo.sv] \
    [file join $m3 rtl sample_format.sv] \
    [file join $m3 rtl adc_debug_packetizer.sv] \
    [file join $m3 rtl m3_dma_source_mux.sv] \
    [file join $m3 rtl m3_capture_controller.sv] \
    [file join $m3 rtl m3_ctrl_regs.sv] \
    [file join $m3 rtl m3_top.sv]]
set tops {an9767_ctrl_cdc an9767_test_source an9767_dac1_interface adc_input_capture adc_async_fifo sample_format adc_debug_packetizer m3_dma_source_mux m3_ctrl_regs m3_top}

foreach top $tops {
    set project_dir [file join $out $top]
    create_project -force ${top}_ooc $project_dir -part xc7z020clg400-2
    set_property XPM_LIBRARIES {XPM_CDC XPM_MEMORY XPM_FIFO} [current_project]
    add_files -norecurse $rtl
    set_property top $top [current_fileset]
    update_compile_order -fileset sources_1
    synth_design -top $top -part xc7z020clg400-2 -mode out_of_context
    if {[llength [get_cells -hier]] == 0} { error "$top synthesized empty" }
    set rpt [file join $project_dir reports]
    file mkdir $rpt
    report_utilization -hierarchical -file [file join $rpt utilization.rpt]
    report_timing_summary -delay_type min_max -max_paths 20 -file [file join $rpt timing_summary.rpt]
    report_drc -file [file join $rpt drc.rpt]
    write_checkpoint -force [file join $project_dir ${top}_synth.dcp]
    puts "M3_OOC_TOP_PASS top=$top cells=[llength [get_cells -hier]]"
    close_project
}
puts "M3_OOC_SYNTH_PASS"
