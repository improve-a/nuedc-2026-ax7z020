# XSCT 2019.1 board launch using only current RUN_ID artifacts.
foreach name {M2_RUN_ID M2_BUILD_ROOT M2_SDK_ROOT} {
    if {![info exists ::env($name)] || $::env($name) eq ""} { error "$name required" }
}
set build [file normalize $::env(M2_BUILD_ROOT)]
set sdk [file normalize $::env(M2_SDK_ROOT)]
if {![file exists [file join $build .m2_generated_directory]] || ![file exists [file join $sdk .m2_generated_directory]]} { error "Unsafe M2 run inputs" }
set bit [file join $build vivado_project m2_dma_ddr.runs impl_1 m2_system_wrapper.bit]
set hdf [file join $build hardware m2_system.hdf]
set init [file join $sdk m2_hw ps7_init.tcl]
set elf [file join $sdk m2_app Debug m2_app.elf]
foreach f [list $bit $hdf $init $elf] { if {![file exists $f] || [file size $f] == 0} { error "Board input missing/empty: $f" } }
connect
puts [targets]
targets -set -filter {name =~ "APU"}
rst -system
after 1000
targets -set -filter {name =~ "xc7z020*"}
fpga -file $bit
targets -set -filter {name =~ "ARM Cortex-A9 MPCore #0"}
if {[catch {stop} e] && ![string match "*Already stopped*" $e]} { error $e }
source $init
ps7_init
ps7_post_config
dow $elf
con
puts "M2_JTAG_PROGRAM_AND_RUN_STARTED"
