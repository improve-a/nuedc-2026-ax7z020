foreach name {HDMI_BIT HDMI_ELF HDMI_PS7_INIT} {
    if {![info exists ::env($name)] || $::env($name) eq "" || ![file exists $::env($name)]} {
        error "$name missing"
    }
}
connect -url tcp:127.0.0.1:3121
targets -set -nocase -filter {name =~ "*APU*"}
rst -system
after 1500
fpga -file [file normalize $::env(HDMI_BIT)]
targets -set -nocase -filter {name =~ "*Cortex-A9*#0"}
source [file normalize $::env(HDMI_PS7_INIT)]
ps7_init
ps7_post_config
rst -processor
dow [file normalize $::env(HDMI_ELF)]
con
puts {HDMI_720P60_JTAG_VOLATILE_LOAD_PASS qspi_flash_written=0}
disconnect
exit 0
