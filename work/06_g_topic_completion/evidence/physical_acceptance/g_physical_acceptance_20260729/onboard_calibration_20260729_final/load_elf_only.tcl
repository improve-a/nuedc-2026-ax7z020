if {![info exists ::env(G_ELF)] || $::env(G_ELF) eq "" || ![file exists $::env(G_ELF)]} {
    error "G_ELF missing"
}
connect -url tcp:127.0.0.1:3121
targets -set -nocase -filter {name =~ "*Cortex-A9*#0"}
stop
dow [file normalize $::env(G_ELF)]
con
puts "G_JTAG_ELF_ONLY_LOAD_PASS PL_REPROGRAMMED=NO"
disconnect
exit 0
