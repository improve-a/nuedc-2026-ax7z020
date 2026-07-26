# XSCT 2019.1 Tcl (not Vivado Tcl).
# Run: E:\vivado\SDK\2019.1\bin\xsct.bat work\00_m0_base\tcl\program_and_run.tcl
# Inputs are selected only from the run named by environment variable M0_RUN_ID.
if {![info exists ::env(M0_RUN_ID)] || $::env(M0_RUN_ID) eq ""} { error "M0_RUN_ID is required" }
set run_id $::env(M0_RUN_ID)
set m0_root [file normalize [file join [file dirname [info script]] ..]]
set run_root [file join $m0_root build runs $run_id]
set ws_root [file join $m0_root sdk_workspace runs $run_id]
if {![file exists [file join $run_root .m0_generated_directory]] || ![file exists [file join $ws_root .m0_generated_directory]]} { error "Unsafe or missing M0 run directory" }
set bitfile [file join $run_root vivado_project m0_base.runs impl_1 m0_system_wrapper.bit]
set hdf [file join $run_root hardware m0_system.hdf]
set init_tcl [file join $ws_root m0_hw ps7_init.tcl]
set elf [file join $ws_root m0_app Debug m0_app.elf]
foreach f [list $bitfile $hdf $init_tcl $elf] { if {![file exists $f]} { error "Required board-test input missing: $f" } }
connect
puts [targets]
targets -set -filter {name =~ "APU"}
rst -system
after 1000
targets -set -filter {name =~ "xc7z020*"}
fpga -file $bitfile
targets -set -filter {name =~ "ARM Cortex-A9 MPCore #0"}
if {[catch {stop} stop_error]} {
    if {![string match "*Already stopped*" $stop_error]} { error $stop_error }
    puts "CPU_ALREADY_STOPPED"
}
source $init_tcl
ps7_init
ps7_post_config
dow $elf
con
puts "PROGRAM_AND_RUN_STARTED"
