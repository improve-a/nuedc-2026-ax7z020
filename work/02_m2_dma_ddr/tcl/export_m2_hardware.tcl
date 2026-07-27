foreach name {M2_RUN_ID M2_BUILD_ROOT} {
    if {![info exists ::env($name)] || $::env($name) eq ""} { error "$name required" }
}
set run_root [file normalize $::env(M2_BUILD_ROOT)]
if {![file exists [file join $run_root .m2_generated_directory]]} { error "Unsafe M2 run directory" }
set xpr [file join $run_root vivado_project m2_dma_ddr.xpr]
set bit [file join $run_root vivado_project m2_dma_ddr.runs impl_1 m2_system_wrapper.bit]
if {![file exists $xpr] || ![file exists $bit]} { error "Project/bit missing" }
open_project $xpr
open_run impl_1
set hw [file join $run_root hardware]
file mkdir $hw
set hwdef [file join $hw m2_system.hwdef]
set hdf [file join $hw m2_system.hdf]
write_hwdef -force -file $hwdef
write_sysdef -force -hwdef $hwdef -bitfile $bit -file $hdf
if {![file exists $hdf] || [file size $hdf] == 0} { error "HDF missing/empty" }
puts "M2D_HARDWARE_EXPORT_PASS $hdf"
close_project
