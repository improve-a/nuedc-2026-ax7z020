set m3 [file normalize [file join [file dirname [info script]] ..]]
set repo [file normalize [file join $m3 .. ..]]
set root [file normalize $::env(M3_BUILD_ROOT)]
create_bd_design m3_system
set ps [create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7:5.5 processing_system7_0]
source -notrace [file join $repo work 00_m0_base config ax7z020_ps7_properties.tcl]
if {![info exists m0_ps7_properties]} {error "M0 PS7 property source missing"}
set_property -dict $m0_ps7_properties $ps
set_property CONFIG.PCW_USE_S_AXI_HP0 {1} $ps

set rst [create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 proc_sys_reset_0]
set_property CONFIG.C_AUX_RESET_HIGH {1} $rst
set gp [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:2.1 gp0_control_interconnect]
set_property -dict [list CONFIG.NUM_SI {1} CONFIG.NUM_MI {4}] $gp
set hp [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:2.1 hp0_memory_interconnect]
set_property -dict [list CONFIG.NUM_SI {1} CONFIG.NUM_MI {1}] $hp
set dma [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_dma:7.1 axi_dma_0]
set_property -dict [list CONFIG.c_include_sg {0} CONFIG.c_include_mm2s {0} CONFIG.c_include_s2mm {1} \
    CONFIG.c_sg_length_width {23} CONFIG.c_include_s2mm_dre {0}] $dma
set m2ip [create_bd_cell -type ip -vlnv user.org:user:m2_stream_subsystem:1.0 m2_stream_subsystem_0]
set m3ip [create_bd_cell -type ip -vlnv user.org:user:m3_top:1.0 m3_top_0]
set_property CONFIG.M4_EXTERNAL_ENABLE {1} $m3ip
set m4ip [create_bd_cell -type ip -vlnv user.org:user:m4_stream_subsystem:1.0 m4_stream_subsystem_0]
set irqcat [create_bd_cell -type ip -vlnv xilinx.com:ip:xlconcat:2.1 irq_concat]
set_property CONFIG.NUM_PORTS {3} $irqcat
set inv [create_bd_cell -type module -reference reset_request_inverter resetn_inverter_0]
set c0 [create_bd_cell -type ip -vlnv xilinx.com:ip:xlconstant:1.1 const_zero_0]
set_property -dict [list CONFIG.CONST_VAL {0} CONFIG.CONST_WIDTH {1}] $c0
set c1 [create_bd_cell -type ip -vlnv xilinx.com:ip:xlconstant:1.1 const_one_0]
set_property -dict [list CONFIG.CONST_VAL {1} CONFIG.CONST_WIDTH {1}] $c1

make_bd_intf_pins_external [get_bd_intf_pins $ps/DDR]
set_property name DDR [get_bd_intf_ports DDR_0]
make_bd_intf_pins_external [get_bd_intf_pins $ps/FIXED_IO]
set_property name FIXED_IO [get_bd_intf_ports FIXED_IO_0]
make_bd_pins_external [get_bd_pins $m3ip/adc_ad1_data_i]
set_property name adc_ad1_data_i [get_bd_ports adc_ad1_data_i_0]
make_bd_pins_external [get_bd_pins $m3ip/adc_ad1_clk_o]
set_property name adc_ad1_clk_o [get_bd_ports adc_ad1_clk_o_0]
foreach port {dac1_data_o dac1_clk_o dac1_wrt_o dac2_data_o dac2_clk_o dac2_wrt_o} {
    make_bd_pins_external [get_bd_pins $m3ip/$port]
    set_property name $port [get_bd_ports ${port}_0]
}

connect_bd_intf_net [get_bd_intf_pins $ps/M_AXI_GP0] [get_bd_intf_pins $gp/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins $gp/M00_AXI] [get_bd_intf_pins $m2ip/S_AXI]
connect_bd_intf_net [get_bd_intf_pins $gp/M01_AXI] [get_bd_intf_pins $m3ip/S_AXI]
connect_bd_intf_net [get_bd_intf_pins $gp/M02_AXI] [get_bd_intf_pins $dma/S_AXI_LITE]
connect_bd_intf_net [get_bd_intf_pins $gp/M03_AXI] [get_bd_intf_pins $m4ip/S_AXI]
connect_bd_intf_net [get_bd_intf_pins $m2ip/M_AXIS] [get_bd_intf_pins $m3ip/S_AXIS_M1]
connect_bd_intf_net [get_bd_intf_pins $m3ip/M_AXIS] [get_bd_intf_pins $dma/S_AXIS_S2MM]
connect_bd_intf_net [get_bd_intf_pins $m3ip/M_AXIS_M4] [get_bd_intf_pins $m4ip/S_AXIS_CANONICAL]
connect_bd_intf_net [get_bd_intf_pins $m4ip/M_AXIS_PACKET] [get_bd_intf_pins $m3ip/S_AXIS_M4_PACKET]
foreach {m3pin m4pin} {
    M_AXIS_M4_SAMPLE_INDEX S_AXIS_CANONICAL_SAMPLE_INDEX
    M_AXIS_M4_SOURCE_ID S_AXIS_CANONICAL_SOURCE_ID
    M_AXIS_M4_M3_CONFIG_VERSION S_AXIS_CANONICAL_M3_CONFIG_VERSION
    m4_capture_start_o capture_start_i
    m4_capture_abort_o capture_abort_i
    m4_soft_reset_o soft_reset_i
    m4_requested_samples_o requested_samples_i
    m4_producer_active_o producer_active_i
    m4_producer_done_o producer_done_i
    m4_producer_fatal_o producer_fatal_i
} {connect_bd_net [get_bd_pins $m3ip/$m3pin] [get_bd_pins $m4ip/$m4pin]}
foreach {m4pin m3pin} {
    packetizer_busy_o m4_packetizer_busy_i
    packetizer_done_o m4_packetizer_done_i
    packetizer_fatal_o m4_packetizer_fatal_i
    packetizer_error_o m4_packetizer_error_i
    samples_sent_o m4_samples_sent_i
} {connect_bd_net [get_bd_pins $m4ip/$m4pin] [get_bd_pins $m3ip/$m3pin]}
connect_bd_intf_net [get_bd_intf_pins $dma/M_AXI_S2MM] [get_bd_intf_pins $hp/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins $hp/M00_AXI] [get_bd_intf_pins $ps/S_AXI_HP0]
connect_bd_net [get_bd_pins $m2ip/dbg_busy_o] [get_bd_pins $m3ip/m1_busy_i]
connect_bd_net [get_bd_pins $c0/dout] [get_bd_pins $m3ip/dma_active_i]
connect_bd_net [get_bd_pins $dma/s2mm_introut] [get_bd_pins $irqcat/In0]
connect_bd_net [get_bd_pins $m3ip/m3_irq_o] [get_bd_pins $irqcat/In1]
connect_bd_net [get_bd_pins $m4ip/m4_irq_o] [get_bd_pins $irqcat/In2]
connect_bd_net [get_bd_pins $irqcat/dout] [get_bd_pins $ps/IRQ_F2P]

set fclk [get_bd_pins $ps/FCLK_CLK0]
foreach pin [list $ps/M_AXI_GP0_ACLK $ps/S_AXI_HP0_ACLK $gp/ACLK $gp/S00_ACLK $gp/M00_ACLK $gp/M01_ACLK $gp/M02_ACLK $gp/M03_ACLK \
    $hp/ACLK $hp/S00_ACLK $hp/M00_ACLK $m2ip/S_AXI_ACLK $m3ip/S_AXI_ACLK \
    $m4ip/S_AXI_ACLK $dma/s_axi_lite_aclk $dma/m_axi_s2mm_aclk $rst/slowest_sync_clk] {connect_bd_net $fclk [get_bd_pins $pin]}
connect_bd_net [get_bd_pins $ps/FCLK_RESET0_N] [get_bd_pins $inv/resetn_in]
connect_bd_net [get_bd_pins $inv/reset_out] [get_bd_pins $rst/ext_reset_in]
connect_bd_net [get_bd_pins $c0/dout] [get_bd_pins $rst/aux_reset_in] [get_bd_pins $rst/mb_debug_sys_rst]
connect_bd_net [get_bd_pins $c1/dout] [get_bd_pins $rst/dcm_locked]
connect_bd_net [get_bd_pins $rst/interconnect_aresetn] [get_bd_pins $gp/ARESETN] [get_bd_pins $gp/S00_ARESETN] \
    [get_bd_pins $gp/M00_ARESETN] [get_bd_pins $gp/M01_ARESETN] [get_bd_pins $gp/M02_ARESETN] \
    [get_bd_pins $gp/M03_ARESETN] \
    [get_bd_pins $hp/ARESETN] [get_bd_pins $hp/S00_ARESETN] [get_bd_pins $hp/M00_ARESETN]
connect_bd_net [get_bd_pins $rst/peripheral_aresetn] [get_bd_pins $m2ip/S_AXI_ARESETN] [get_bd_pins $m3ip/S_AXI_ARESETN] [get_bd_pins $m4ip/S_AXI_ARESETN] [get_bd_pins $dma/axi_resetn]

foreach {cell offset} [list $m2ip 0x43C00000 $m3ip 0x43C10000 $m4ip 0x43C20000 $dma 0x40400000] {
    set seg [get_bd_addr_segs $cell/[expr {$cell eq $dma ? "S_AXI_LITE" : "S_AXI"}]/*]
    if {[llength $seg] != 1} {error "register segment missing for $cell: $seg"}
    assign_bd_address -offset $offset -range 64K -target_address_space [get_bd_addr_spaces $ps/Data] $seg
}
assign_bd_address [get_bd_addr_segs $ps/S_AXI_HP0/HP0_DDR_LOWOCM]
validate_bd_design

foreach {prop expected} {CONFIG.c_include_sg 0 CONFIG.c_include_mm2s 0 CONFIG.c_include_s2mm 1 \
    CONFIG.c_s_axis_s2mm_tdata_width 32 CONFIG.c_sg_length_width 23 CONFIG.c_include_s2mm_dre 0} {
    if {[get_property $prop $dma] ne $expected} {error "$prop expected=$expected actual=[get_property $prop $dma]"}
}
if {[get_property CONFIG.C_AUX_RESET_HIGH $rst] ne "1"} {
    error "proc_sys_reset aux_reset_in is tied low, so C_AUX_RESET_HIGH must be 1"
}
foreach {name offset} {m2_stream_subsystem_0 0x43C00000 m3_top_0 0x43C10000 m4_stream_subsystem_0 0x43C20000 axi_dma_0 0x40400000} {
    set seg [get_bd_addr_segs -of_objects [get_bd_addr_spaces $ps/Data] -filter "NAME =~ *$name*"]
    if {[llength $seg] != 1 || [get_property OFFSET $seg] ne $offset} {error "address readback failed $name $seg"}
}
foreach port {adc_ad1_data_i adc_ad1_clk_o dac1_data_o dac1_clk_o dac1_wrt_o dac2_data_o dac2_clk_o dac2_wrt_o} {
    if {[llength [get_bd_ports $port]] != 1} {error "M3 external port missing: $port"}
}
save_bd_design
puts "M3_BD_VALIDATE_PASS"
puts "M3_ADDRESS_MAP_PASS"
puts "M3_DMA_FROZEN_CONFIG_PASS"
puts "M3_AUX_RESET_POLARITY_PASS"
puts "M3_AN9767_PORT_READBACK_PASS"
