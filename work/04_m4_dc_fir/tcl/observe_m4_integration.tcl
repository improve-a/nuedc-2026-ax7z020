foreach name {M4_OBS_PROJECT M4_OBS_REPORT} {
    if {![info exists ::env($name)] || $::env($name) eq ""} {error "$name required"}
}
proc write_kv {fd key value} {puts $fd "$key=$value"}
proc pin_net {pin} {
    set nets [get_bd_nets -quiet -of_objects [get_bd_pins $pin]]
    if {[llength $nets] != 1} {return "INVALID_NET_COUNT_[llength $nets]"}
    return [get_property NAME [lindex $nets 0]]
}
proc intf_net {pin} {
    set nets [get_bd_intf_nets -quiet -of_objects [get_bd_intf_pins $pin]]
    if {[llength $nets] != 1} {return "INVALID_INTF_NET_COUNT_[llength $nets]"}
    return [get_property NAME [lindex $nets 0]]
}
open_project [file normalize $::env(M4_OBS_PROJECT)]
open_bd_design [get_files */m3_system.bd]
validate_bd_design
set m4 [get_bd_cells m4_stream_subsystem_0]
set m3 [get_bd_cells m3_top_0]
set ps [get_bd_cells processing_system7_0]
set irq [get_bd_cells irq_concat]
set seg [get_bd_addr_segs -of_objects [get_bd_addr_spaces $ps/Data] -filter {NAME =~ *m4_stream_subsystem_0*}]
if {[llength $seg] != 1} {error "M4 observed address segment count=[llength $seg]"}
set fd [open [file normalize $::env(M4_OBS_REPORT)] w]
write_kv $fd BD_VALIDATE PASS
write_kv $fd M4_VLNV [get_property VLNV $m4]
write_kv $fd M4_ADDRESS [get_property OFFSET $seg]
write_kv $fd M4_RANGE [get_property RANGE $seg]
write_kv $fd M3_EXTERNAL_ENABLE [get_property CONFIG.M4_EXTERNAL_ENABLE $m3]
write_kv $fd IRQ_CONCAT_PORTS [get_property CONFIG.NUM_PORTS $irq]
write_kv $fd M4_CLOCK_NET [pin_net m4_stream_subsystem_0/S_AXI_ACLK]
write_kv $fd M4_RESET_NET [pin_net m4_stream_subsystem_0/S_AXI_ARESETN]
write_kv $fd M4_IRQ_NET [pin_net m4_stream_subsystem_0/m4_irq_o]
write_kv $fd CONTROL_INTF_NET [intf_net m4_stream_subsystem_0/S_AXI]
write_kv $fd CANONICAL_INTF_NET [intf_net m4_stream_subsystem_0/S_AXIS_CANONICAL]
write_kv $fd PACKET_INTF_NET [intf_net m4_stream_subsystem_0/M_AXIS_PACKET]
foreach pin {capture_start_i capture_abort_i soft_reset_i requested_samples_i producer_active_i producer_done_i producer_fatal_i packetizer_busy_o packetizer_done_o packetizer_fatal_o packetizer_error_o samples_sent_o} {
    write_kv $fd [string toupper $pin]_NET [pin_net m4_stream_subsystem_0/$pin]
}
write_kv $fd M4_INTERFACE_PINS [join [lsort [get_property NAME [get_bd_intf_pins -of_objects $m4]]] ,]
write_kv $fd M4_SCALAR_PINS [join [lsort [get_property NAME [get_bd_pins -of_objects $m4]]] ,]
close $fd
close_project
puts "M4_INTEGRATION_OBSERVATION_TCL_PASS"
exit 0
