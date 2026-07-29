foreach name {G_HDF G_SDK_ROOT G_GIT_HEAD G_RUN_ID} {if {![info exists ::env($name)] || $::env($name) eq ""} {error "$name required"}}
set g [file normalize [file join [file dirname [info script]] ..]]
set ws [file normalize $::env(G_SDK_ROOT)]
if {![file exists [file join $ws .g_sdk_workspace]]} {error "unsafe SDK workspace $ws"}
setws $ws
createhw -name g_hw -hwspec [file normalize $::env(G_HDF)]
createapp -name g_app -hwproject g_hw -proc ps7_cortexa9_0 -os standalone -lang C -app {Empty Application}
configapp -app g_app -add libraries m
configapp -app g_app -add compiler-misc {-O3}
set dst [file join $ws g_app src]
foreach f [glob -nocomplain -directory [file join $g sw src] *.c *.h] {file copy -force $f $dst}
foreach d {display_ctrl dynclk} {file mkdir [file join $dst $d];foreach f [glob -directory [file join $g sw src $d] *] {file copy -force $f [file join $dst $d]}}
file copy -force [file join $g sw lscript.ld] [file join $dst lscript.ld]
file copy -force [file join $g .. 04_m4_dc_fir sw m4_regs.h] [file join $dst m4_regs.h]
set id [open [file join $dst g_build_identity.h] w]
puts $id "#ifndef G_BUILD_IDENTITY_H\n#define G_BUILD_IDENTITY_H\n#define G_BUILD_RUN_ID \"$::env(G_RUN_ID)\"\n#define G_BUILD_GIT_HEAD \"$::env(G_GIT_HEAD)\"\n#endif"
close $id
projects -build
set elf [file join $ws g_app Debug g_app.elf]
if {![file exists $elf] || [file size $elf] == 0} {error "G ELF missing $elf"}
puts "G_SOFTWARE_BUILD_PASS elf=$elf"
