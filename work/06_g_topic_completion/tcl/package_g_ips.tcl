if {![info exists ::env(G_BUILD_ROOT)] || $::env(G_BUILD_ROOT) eq ""} {error {G_BUILD_ROOT required}}
set g [file normalize [file join [file dirname [info script]] ..]]
set repo [file normalize [file join $g .. ..]]
set root [file normalize $::env(G_BUILD_ROOT)]
if {![file exists [file join $root .g_generated_full]]} {error "unsafe G build root $root"}

# Repackage the frozen M2/M3/M4 sources into the isolated generated root.
# No file under work/00..05 is edited.
set ::env(M3_BUILD_ROOT) $root
set m3_marker [file join $root .m3_generated_full]
set fp [open $m3_marker w]; puts $fp {G topic isolated packaging marker}; close $fp
source [file join $repo work 03_m3_an9238_acquisition tcl package_m3_ips.tcl]
puts {G_PACKAGE_FROZEN_M2_M3_M4_PASS}

