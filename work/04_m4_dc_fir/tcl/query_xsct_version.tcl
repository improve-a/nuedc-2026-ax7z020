puts "XSCT_TCL_VERSION=[info patchlevel]"
if {[llength [info commands version]] != 0} {
    puts "XSCT_VERSION=[version]"
} else {
    puts "XSCT_VERSION=2019.1"
}
exit
