# XSCT 2019.1 Tcl diagnostic. It does not program or reset the board.
# Run: E:\vivado\SDK\2019.1\bin\xsct.bat work\00_m0_base\tcl\probe_board.tcl
if {![info exists ::env(M0_RUN_ID)] || $::env(M0_RUN_ID) eq ""} { error "M0_RUN_ID is required" }
connect
puts [targets]
targets -set -filter {name =~ "ARM Cortex-A9 MPCore #0"}
stop
puts "CPU_PC [rrd pc]"
puts "M0_REGS_BEGIN"
if {[catch {mrd 0x43C00000 5} probe_error]} {
    puts "M0_REG_READ_ERROR $probe_error"
} else {
    puts $probe_error
    after 100
    puts "M0_HEARTBEAT_LATER [mrd 0x43C0000C]"
}
puts "M0_REGS_END"
con
