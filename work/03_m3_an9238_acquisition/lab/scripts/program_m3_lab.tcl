foreach name {M3_BIT M3_ELF M3_PS7_INIT} {
    if {![info exists ::env($name)] || $::env($name) eq ""} {
        error "$name is required"
    }
}

connect -url tcp:127.0.0.1:3121
puts "=== CONNECTIONS ==="
puts [connect -list]
puts "=== JTAG TARGETS ==="
puts [jtag targets]
puts [jtag targets -target-properties]
puts "=== DEBUG TARGETS ==="
puts [targets]
puts [targets -target-properties]

targets -set -filter {name =~ "APU"}
rst -system
after 1000

targets -set -filter {name =~ "xc7z020*"}
fpga -file [file normalize $::env(M3_BIT)]
puts "M3_BITSTREAM_PROGRAM_PASS"

targets -set -filter {name =~ "ARM Cortex-A9 MPCore #0"}
if {[catch {stop} stop_error] && ![string match "*Already stopped*" $stop_error]} {
    error $stop_error
}
source [file normalize $::env(M3_PS7_INIT)]
ps7_init
ps7_post_config
dow [file normalize $::env(M3_ELF)]
puts "M3_ELF_DOWNLOAD_PASS"
con
puts "M3_ELF_RUN_STARTED"
disconnect
exit 0
