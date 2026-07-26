# XSCT 2019.1 Tcl. Run with E:\vivado\SDK\2019.1\bin\xsct.bat work\00_m0_base\sw\create_workspace.tcl
# Requires environment variable M0_RUN_ID and the matching HDF.
if {![info exists ::env(M0_RUN_ID)] || $::env(M0_RUN_ID) eq ""} { error "M0_RUN_ID is required" }
set run_id $::env(M0_RUN_ID)
set m0_root [file normalize [file join [file dirname [info script]] ..]]
set run_root [file join $m0_root build runs $run_id]
set ws_root [file join $m0_root sdk_workspace runs $run_id]
if {![file exists [file join $run_root .m0_generated_directory]] || ![file exists [file join $ws_root .m0_generated_directory]]} { error "Unsafe or missing M0 run directory" }
set hdf [file join $run_root hardware m0_system.hdf]
if {![file exists $hdf]} { error "HDF missing: $hdf" }
setws $ws_root
if {![file isdirectory [file join $ws_root m0_hw]]} {
    createhw -name m0_hw -hwspec $hdf
}
if {![file isdirectory [file join $ws_root m0_app]]} {
    createapp -name m0_app -hwproject m0_hw -proc ps7_cortexa9_0 -os standalone -lang C -app {Empty Application}
}
file copy -force [file join $m0_root sw src main.c] [file join $ws_root m0_app src main.c]
file copy -force [file join $m0_root sw lscript.ld] [file join $ws_root m0_app src lscript.ld]
projects -build
set elf [file join $ws_root m0_app Debug m0_app.elf]
if {![file exists $elf]} { error "ELF missing after build: $elf" }
puts "SDK_ELF_PASS $elf"
