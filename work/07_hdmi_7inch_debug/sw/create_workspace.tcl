foreach name {HDMI_HDF HDMI_SDK_ROOT} {
    if {![info exists ::env($name)] || $::env($name) eq ""} {error "$name required"}
}
set here [file normalize [file dirname [info script]]]
set ws [file normalize $::env(HDMI_SDK_ROOT)]
if {![file exists [file join $ws .hdmi_debug_workspace]]} {error "unsafe SDK workspace $ws"}
setws $ws
createhw -name hdmi_hw -hwspec [file normalize $::env(HDMI_HDF)]
createapp -name hdmi_uart -hwproject hdmi_hw -proc ps7_cortexa9_0 -os standalone -lang C -app {Empty Application}
configapp -app hdmi_uart -add compiler-misc {-O2 -Wall}
set dst [file join $ws hdmi_uart src]
file copy -force [file join $here src main.c] [file join $dst main.c]
projects -build
set elf [file join $ws hdmi_uart Debug hdmi_uart.elf]
if {![file exists $elf] || [file size $elf] == 0} {error "HDMI ELF missing $elf"}
puts "HDMI_UART_SOFTWARE_BUILD_PASS elf=$elf"
