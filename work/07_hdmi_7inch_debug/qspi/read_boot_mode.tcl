connect -url tcp:127.0.0.1:3121
targets -set -nocase -filter {name =~ "*Cortex-A9*#0"}
set raw [mrd 0xF800025C]
puts "G_QSPI_BOOT_MODE_READBACK $raw"
disconnect
exit 0
