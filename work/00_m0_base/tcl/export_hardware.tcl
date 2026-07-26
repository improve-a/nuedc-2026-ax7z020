# Vivado 2019.1 batch Tcl. Requires environment variable M0_RUN_ID.
if {![info exists ::env(M0_RUN_ID)] || $::env(M0_RUN_ID) eq ""} { error "M0_RUN_ID is required" }
set run_id $::env(M0_RUN_ID)
set m0_root [file normalize [file join [file dirname [info script]] ..]]
set run_root [file join $m0_root build runs $run_id]
if {![file exists [file join $run_root .m0_generated_directory]]} { error "Unsafe or missing M0 run directory: $run_root" }
set xpr [file join $run_root vivado_project m0_base.xpr]
set bitfile [file join $run_root vivado_project m0_base.runs impl_1 m0_system_wrapper.bit]
if {![file exists $xpr] || ![file exists $bitfile]} { error "Project or bitstream missing" }
open_project $xpr
open_run impl_1
set hw_dir [file join $run_root hardware]
file mkdir $hw_dir
set hwdef [file join $hw_dir m0_system.hwdef]
set hdf [file join $hw_dir m0_system.hdf]
write_hwdef -force -file $hwdef
write_sysdef -force -hwdef $hwdef -bitfile $bitfile -file $hdf
if {![file exists $hdf]} { error "HDF was not created: $hdf" }
puts "HDF_PASS $hdf"
close_project
