foreach name {QSPI_HDF QSPI_SDK_ROOT QSPI_PRODUCT_COMMIT QSPI_RUN_ID} {
    if {![info exists ::env($name)] || $::env($name) eq ""} {
        error "$name required"
    }
}

set qspi_root [file normalize [file dirname [info script]]]
set g_root [file normalize [file join $qspi_root .. .. 06_g_topic_completion]]
set sdk_root [file normalize $::env(QSPI_SDK_ROOT)]
if {![file exists [file join $sdk_root .g_qspi_sdk_workspace]]} {
    error "unsafe QSPI SDK workspace $sdk_root"
}

setws $sdk_root
createhw -name g_qspi_hw -hwspec [file normalize $::env(QSPI_HDF)]
createapp -name fsbl -hwproject g_qspi_hw -proc ps7_cortexa9_0 -os standalone -lang C -app {Zynq FSBL}
createapp -name g_qspi_app -hwproject g_qspi_hw -proc ps7_cortexa9_0 -os standalone -lang C -app {Empty Application}
configapp -app g_qspi_app -add libraries m
configapp -app g_qspi_app -add compiler-misc {-O3}

set dst [file join $sdk_root g_qspi_app src]
foreach f [glob -nocomplain -directory [file join $g_root sw src] *.c *.h] {
    file copy -force $f $dst
}
foreach d {display_ctrl dynclk} {
    file mkdir [file join $dst $d]
    foreach f [glob -directory [file join $g_root sw src $d] *] {
        file copy -force $f [file join $dst $d]
    }
}
file copy -force [file join $qspi_root g_qspi_lscript.ld] [file join $dst lscript.ld]
file copy -force [file join $g_root .. 04_m4_dc_fir sw m4_regs.h] [file join $dst m4_regs.h]
set id [open [file join $dst g_build_identity.h] w]
puts $id "#ifndef G_BUILD_IDENTITY_H\n#define G_BUILD_IDENTITY_H\n#define G_BUILD_RUN_ID \"$::env(QSPI_RUN_ID)\"\n#define G_BUILD_GIT_HEAD \"$::env(QSPI_PRODUCT_COMMIT)\"\n#endif"
close $id

projects -build

set fsbl_elf [file join $sdk_root fsbl Debug fsbl.elf]
set app_elf [file join $sdk_root g_qspi_app Debug g_qspi_app.elf]
foreach artifact [list $fsbl_elf $app_elf] {
    if {![file exists $artifact] || [file size $artifact] == 0} {
        error "QSPI build artifact missing $artifact"
    }
}
puts "G_QSPI_SOFTWARE_BUILD_PASS fsbl=$fsbl_elf app=$app_elf"
