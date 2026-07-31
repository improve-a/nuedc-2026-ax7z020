# XSCT 2019.1: create a fresh standalone BSP/application from the current M3 HDF.
foreach name {M3_RUN_ID M3_HDF M3_SDK_ROOT M3_GENERATED_ROOT M3_GIT_HEAD M3_SOURCE_MANIFEST_HASH} {
    if {![info exists ::env($name)] || $::env($name) eq ""} { error "$name required" }
}
set m3 [file normalize [file join [file dirname [info script]] ..]]
set hdf [file normalize $::env(M3_HDF)]
set ws [file normalize $::env(M3_SDK_ROOT)]
set generated [file normalize $::env(M3_GENERATED_ROOT)]
if {![file exists $hdf]} { error "HDF missing: $hdf" }
if {![file exists [file join $ws .m3_generated_directory]]} { error "Unsafe M3 SDK workspace" }

# SDK 2019.1 can fail while deleting unused ARM variants on monitored Windows
# filesystems. Patch only a per-run repository copy; vendor files stay read-only.
set vendor_standalone {E:/vivado/SDK/2019.1/data/embeddedsw/lib/bsp/standalone_v7_0}
set local_repo [file join $generated sw_repo]
set local_standalone [file join $local_repo bsp standalone_v7_0]
if {![file exists [file join $local_standalone data standalone.tcl]]} {
    file mkdir [file dirname $local_standalone]
    file copy -force $vendor_standalone $local_standalone
    set generator [file join $local_standalone data standalone.tcl]
    set f [open $generator r]; set body [read $f]; close $f
    set body [string map [list {file delete -force $armsrcdir} {catch {file delete -force $armsrcdir}}] $body]
    set f [open $generator w]; puts -nonewline $f $body; close $f
}

setws $ws
repo -set $local_repo
createhw -name m3_hw -hwspec $hdf
createapp -name m3_app -hwproject m3_hw -proc ps7_cortexa9_0 -os standalone -lang C -app {Empty Application}
file copy -force [file join $m3 sw src main.c] [file join $ws m3_app src main.c]
set m4 [file normalize [file join $m3 .. 04_m4_dc_fir]]
set m4_regs [file join $m4 sw m4_regs.h]
if {![file exists $m4_regs]} { error "M4 software register contract missing: $m4_regs" }
file copy -force $m4_regs [file join $ws m3_app src m4_regs.h]
set identity [file join $ws m3_app src m3_build_identity.h]
set f [open $identity w]
puts $f "#ifndef M3_BUILD_IDENTITY_H"
puts $f "#define M3_BUILD_IDENTITY_H"
puts $f "#define M3_BUILD_RUN_ID \"$::env(M3_RUN_ID)\""
puts $f "#define M3_BUILD_GIT_HEAD \"$::env(M3_GIT_HEAD)\""
puts $f "#define M3_BUILD_SOURCE_MANIFEST_HASH \"$::env(M3_SOURCE_MANIFEST_HASH)\""
puts $f "#endif"
close $f
file copy -force [file join $m3 sw lscript.ld] [file join $ws m3_app src lscript.ld]
projects -build
set elf [file join $ws m3_app Debug m3_app.elf]
set xp [file join $ws m3_app_bsp ps7_cortexa9_0 include xparameters.h]
foreach f [list $elf $xp] { if {![file exists $f] || [file size $f] == 0} { error "SDK output missing/empty: $f" } }
puts "M3_SOFTWARE_BUILD_PASS $elf"
