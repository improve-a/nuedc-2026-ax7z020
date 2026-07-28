connect -url tcp:127.0.0.1:3121
puts "=== CONNECTIONS ==="
puts [connect -list]
puts "=== JTAG TARGETS ==="
puts [jtag targets]
puts [jtag targets -target-properties]
puts "=== DEBUG TARGETS ==="
puts [targets]
puts [targets -target-properties]
disconnect
exit 0
