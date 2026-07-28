connect -url tcp:127.0.0.1:3121
targets -set -filter {name =~ "ARM Cortex-A9 MPCore #0"}
mwr 0x43C10044 0x00000008
puts "M3_SOFT_RESET_REGISTER_WRITE_PASS"
disconnect
exit 0
