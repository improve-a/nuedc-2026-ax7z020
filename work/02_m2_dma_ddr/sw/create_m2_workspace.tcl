# XSCT 2019.1: fresh BSP/application for the current M2 run only.
foreach name {M2_RUN_ID M2_BUILD_ROOT M2_SDK_ROOT} {
    if {![info exists ::env($name)] || $::env($name) eq ""} { error "$name required" }
}
set m2 [file normalize [file join [file dirname [info script]] ..]]
set run_root [file normalize $::env(M2_BUILD_ROOT)]
set ws [file normalize $::env(M2_SDK_ROOT)]
if {![file exists [file join $run_root .m2_generated_directory]] || ![file exists [file join $ws .m2_generated_directory]]} { error "Unsafe M2 workspace" }
set hdf [file join $run_root hardware m2_system.hdf]
if {![file exists $hdf]} { error "HDF missing: $hdf" }
# SDK 2019.1 copies every ARM architecture into a BSP and then recursively
# deletes the unused tree. Windows file monitoring can briefly lock one copied
# file and make that non-functional cleanup fatal. Use a per-RUN_ID repository
# copy and make only the final unused-tree deletion best-effort. The selected
# Cortex-A9 sources and all driver generators remain the original 2019.1 files.
set vendor_standalone {E:/vivado/SDK/2019.1/data/embeddedsw/lib/bsp/standalone_v7_0}
set local_repo [file join $run_root sw_repo]
set local_standalone [file join $local_repo bsp standalone_v7_0]
if {![file exists [file join $local_standalone data standalone.tcl]]} {
    file mkdir [file dirname $local_standalone]
    file copy -force $vendor_standalone $local_standalone
    set generator [file join $local_standalone data standalone.tcl]
    set f [open $generator r]; set text [read $f]; close $f
    set text [string map [list {file delete -force $armsrcdir} {catch {file delete -force $armsrcdir}}] $text]
    set f [open $generator w]; puts -nonewline $f $text; close $f
}
setws $ws
repo -set $local_repo
createhw -name m2_hw -hwspec $hdf
createapp -name m2_app -hwproject m2_hw -proc ps7_cortexa9_0 -os standalone -lang C -app {Empty Application}
file copy -force [file join $m2 sw src main.c] [file join $ws m2_app src main.c]
file copy -force [file join $m2 sw lscript.ld] [file join $ws m2_app src lscript.ld]
projects -build
set elf [file join $ws m2_app Debug m2_app.elf]
set xp [file join $ws m2_app_bsp ps7_cortexa9_0 include xparameters.h]
foreach f [list $elf $xp] { if {![file exists $f] || [file size $f] == 0} { error "SDK output missing/empty: $f" } }
puts "M2D_SOFTWARE_BUILD_PASS $elf"
