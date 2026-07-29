foreach name {G_HDMI_REF_BIT G_HDMI_REF_ELF G_HDMI_REF_PS7_INIT} {
    if {![info exists ::env($name)] || $::env($name) eq "" || ![file exists $::env($name)]} {
        error "$name missing"
    }
}

connect -url tcp:127.0.0.1:3121
targets -set -nocase -filter {name =~ "*APU*"}
rst -system
after 1500
fpga -file [file normalize $::env(G_HDMI_REF_BIT)]
targets -set -nocase -filter {name =~ "*Cortex-A9*#0"}
source [file normalize $::env(G_HDMI_REF_PS7_INIT)]
ps7_init
ps7_post_config
rst -processor
dow [file normalize $::env(G_HDMI_REF_ELF)]
con
puts {G_HDMI_VENDOR_REFERENCE_LOAD_PASS mode=JTAG_VOLATILE_ONLY expected_display=800x600_picture qspi_flash_written=0}
disconnect
exit 0
