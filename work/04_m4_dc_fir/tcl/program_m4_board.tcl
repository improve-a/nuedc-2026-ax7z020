foreach name {M4_BIT M4_ELF M4_PS7_INIT} {
    if {![info exists ::env($name)] || $::env($name) eq "" || ![file exists $::env($name)]} {error "$name missing"}
}
connect -url tcp:127.0.0.1:3121
targets -set -nocase -filter {name =~ "*APU*"}
rst -system
after 1500
fpga -file [file normalize $::env(M4_BIT)]
targets -set -nocase -filter {name =~ "*Cortex-A9*#0"}
source [file normalize $::env(M4_PS7_INIT)]
ps7_init
ps7_post_config
rst -processor
dow [file normalize $::env(M4_ELF)]
con
puts "M4_JTAG_VOLATILE_PROGRAM_PASS"
disconnect
exit 0
