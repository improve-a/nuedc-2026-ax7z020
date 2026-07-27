# Formal M2 block design. Sourced from create_m2_project.tcl.
set m2 [file normalize [file join [file dirname [info script]] ..]]
set repo [file normalize [file join $m2 .. ..]]
set run_root [file normalize $::env(M2_BUILD_ROOT)]

create_bd_design m2_system
set ps [create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7:5.5 processing_system7_0]
source -notrace [file join $repo work 00_m0_base config ax7z020_ps7_properties.tcl]
if {![info exists m0_ps7_properties]} { error "M0 PS7 property source missing" }
set_property -dict $m0_ps7_properties $ps
set_property CONFIG.PCW_USE_S_AXI_HP0 {1} $ps

set rst [create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 proc_sys_reset_0]
set_property CONFIG.C_AUX_RESET_HIGH {1} $rst
set gp [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:2.1 gp0_control_interconnect]
set_property -dict [list CONFIG.NUM_SI {1} CONFIG.NUM_MI {2}] $gp
set hp [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:2.1 hp0_memory_interconnect]
set_property -dict [list CONFIG.NUM_SI {1} CONFIG.NUM_MI {1}] $hp
set dma [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_dma:7.1 axi_dma_0]
set_property -dict [list \
    CONFIG.c_include_sg {0} \
    CONFIG.c_include_mm2s {0} \
    CONFIG.c_include_s2mm {1} \
    CONFIG.c_sg_length_width {23} \
    CONFIG.c_include_s2mm_dre {0}] $dma
set m2ip [create_bd_cell -type ip -vlnv user.org:user:m2_stream_subsystem:1.0 m2_stream_subsystem_0]
set_property CONFIG.C_S_AXI_ADDR_WIDTH {16} $m2ip
set irqcat [create_bd_cell -type ip -vlnv xilinx.com:ip:xlconcat:2.1 irq_concat]
set_property CONFIG.NUM_PORTS {1} $irqcat
set inv [create_bd_cell -type module -reference reset_request_inverter resetn_inverter_0]
set c0 [create_bd_cell -type ip -vlnv xilinx.com:ip:xlconstant:1.1 const_zero_0]
set_property -dict [list CONFIG.CONST_VAL {0} CONFIG.CONST_WIDTH {1}] $c0
set c1 [create_bd_cell -type ip -vlnv xilinx.com:ip:xlconstant:1.1 const_one_0]
set_property -dict [list CONFIG.CONST_VAL {1} CONFIG.CONST_WIDTH {1}] $c1

make_bd_intf_pins_external [get_bd_intf_pins $ps/DDR]
set_property name DDR [get_bd_intf_ports DDR_0]
make_bd_intf_pins_external [get_bd_intf_pins $ps/FIXED_IO]
set_property name FIXED_IO [get_bd_intf_ports FIXED_IO_0]

# GP0 has two parallel control slaves; DMA data reaches DDR only through HP0.
connect_bd_intf_net [get_bd_intf_pins $ps/M_AXI_GP0] [get_bd_intf_pins $gp/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins $gp/M00_AXI] [get_bd_intf_pins $m2ip/S_AXI]
connect_bd_intf_net [get_bd_intf_pins $gp/M01_AXI] [get_bd_intf_pins $dma/S_AXI_LITE]
connect_bd_intf_net [get_bd_intf_pins $m2ip/M_AXIS] [get_bd_intf_pins $dma/S_AXIS_S2MM]
connect_bd_intf_net [get_bd_intf_pins $dma/M_AXI_S2MM] [get_bd_intf_pins $hp/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins $hp/M00_AXI] [get_bd_intf_pins $ps/S_AXI_HP0]
connect_bd_net [get_bd_pins $dma/s2mm_introut] [get_bd_pins $irqcat/In0]
connect_bd_net [get_bd_pins $irqcat/dout] [get_bd_pins $ps/IRQ_F2P]

set fclk [get_bd_pins $ps/FCLK_CLK0]
foreach pin [list \
    $ps/M_AXI_GP0_ACLK $ps/S_AXI_HP0_ACLK \
    $gp/ACLK $gp/S00_ACLK $gp/M00_ACLK $gp/M01_ACLK \
    $hp/ACLK $hp/S00_ACLK $hp/M00_ACLK \
    $m2ip/S_AXI_ACLK $dma/s_axi_lite_aclk $dma/m_axi_s2mm_aclk \
    $rst/slowest_sync_clk] {
    connect_bd_net $fclk [get_bd_pins $pin]
}
connect_bd_net [get_bd_pins $ps/FCLK_RESET0_N] [get_bd_pins $inv/resetn_in]
connect_bd_net [get_bd_pins $inv/reset_out] [get_bd_pins $rst/ext_reset_in]
connect_bd_net [get_bd_pins $c0/dout] [get_bd_pins $rst/aux_reset_in] [get_bd_pins $rst/mb_debug_sys_rst]
connect_bd_net [get_bd_pins $c1/dout] [get_bd_pins $rst/dcm_locked]
connect_bd_net [get_bd_pins $rst/interconnect_aresetn] \
    [get_bd_pins $gp/ARESETN] [get_bd_pins $gp/S00_ARESETN] [get_bd_pins $gp/M00_ARESETN] [get_bd_pins $gp/M01_ARESETN] \
    [get_bd_pins $hp/ARESETN] [get_bd_pins $hp/S00_ARESETN] [get_bd_pins $hp/M00_ARESETN]
connect_bd_net [get_bd_pins $rst/peripheral_aresetn] [get_bd_pins $m2ip/S_AXI_ARESETN] [get_bd_pins $dma/axi_resetn]

# Explicit, frozen byte addresses.
set m2seg [get_bd_addr_segs $m2ip/S_AXI/*]
if {[llength $m2seg] != 1} { error "Expected M2 register segment; got $m2seg" }
assign_bd_address -offset 0x43C00000 -range 64K -target_address_space [get_bd_addr_spaces $ps/Data] $m2seg
set dmaseg [get_bd_addr_segs $dma/S_AXI_LITE/*]
if {[llength $dmaseg] != 1} { error "Expected DMA register segment; got $dmaseg" }
assign_bd_address -offset 0x40400000 -range 64K -target_address_space [get_bd_addr_spaces $ps/Data] $dmaseg
assign_bd_address [get_bd_addr_segs $ps/S_AXI_HP0/HP0_DDR_LOWOCM]

validate_bd_design

# Machine assertions: PS import, DMA mode/width, address readback, topology.
foreach {prop expected} {
    CONFIG.PCW_USE_M_AXI_GP0 1 CONFIG.PCW_USE_S_AXI_HP0 1
    CONFIG.PCW_USE_FABRIC_INTERRUPT 1 CONFIG.PCW_IRQ_F2P_INTR 1
    CONFIG.PCW_EN_DDR 1 CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ 50
} {
    if {[get_property $prop $ps] ne $expected} { error "$prop expected $expected actual [get_property $prop $ps]" }
}
foreach {prop expected} {
    CONFIG.c_include_sg 0 CONFIG.c_include_mm2s 0 CONFIG.c_include_s2mm 1
    CONFIG.c_s_axis_s2mm_tdata_width 32 CONFIG.c_sg_length_width 23 CONFIG.c_include_s2mm_dre 0
} {
    if {[get_property $prop $dma] ne $expected} { error "$prop expected $expected actual [get_property $prop $dma]" }
}
set m2map [get_bd_addr_segs -of_objects [get_bd_addr_spaces $ps/Data] -filter {NAME =~ *m2_stream_subsystem_0*}]
set dmamap [get_bd_addr_segs -of_objects [get_bd_addr_spaces $ps/Data] -filter {NAME =~ *axi_dma_0*}]
set m2range [get_property RANGE $m2map]
set dmarange [get_property RANGE $dmamap]
if {[llength $m2map] != 1 || [get_property OFFSET $m2map] ne "0x43C00000" || ($m2range ne "64K" && $m2range ne "65536" && $m2range ne "0x00010000")} { error "M2 address readback failed: $m2map offset=[get_property OFFSET $m2map] range=$m2range" }
if {[llength $dmamap] != 1 || [get_property OFFSET $dmamap] ne "0x40400000" || ($dmarange ne "64K" && $dmarange ne "65536" && $dmarange ne "0x00010000")} { error "DMA address readback failed: $dmamap offset=[get_property OFFSET $dmamap] range=$dmarange" }
if {[expr {0x40400000 + 65536}] > 0x43C00000 && [expr {0x43C00000 + 65536}] > 0x40400000} { error "PL address overlap" }
foreach required [list \
    [get_bd_intf_nets -of_objects [get_bd_intf_pins $m2ip/M_AXIS]] \
    [get_bd_intf_nets -of_objects [get_bd_intf_pins $dma/M_AXI_S2MM]] \
    [get_bd_nets -of_objects [get_bd_pins $dma/s2mm_introut]] \
    [get_bd_nets -of_objects [get_bd_pins $dma/axi_resetn]]] {
    if {[llength $required] != 1} { error "Required M2 connection missing or ambiguous: $required" }
}
save_bd_design

set reports [file join $run_root reports]
file mkdir $reports
set fh [open [file join $reports m2c_tool_confirmed.txt] w]
puts $fh "PART=[get_property PART [current_project]]"
puts $fh "PS7_SOURCE=[file join $repo work 00_m0_base config ax7z020_ps7_properties.tcl]"
puts $fh "M2_CONTROL=0x43C00000/65536 TOOL_CONFIRMED"
puts $fh "AXI_DMA=0x40400000/65536 TOOL_CONFIRMED"
puts $fh "GP0_TOPOLOGY=M2_CONTROL,DMA_CONTROL PARALLEL TOOL_CONFIRMED"
puts $fh "HP0_TOPOLOGY=DMA_S2MM_TO_HP0 TOOL_CONFIRMED"
puts $fh "IRQ_TOPOLOGY=S2MM_INTROUT_TO_IRQ_F2P TOOL_CONFIRMED"
puts $fh "ILA=OMITTED; functional simulation and DMA IRQ/DDR board evidence are authoritative"
foreach obj [list $ps $dma $gp $hp $rst] {
    puts $fh "OBJECT=[get_property NAME $obj] VLNV=[get_property VLNV $obj]"
    foreach p [lsort [list_property $obj]] {
        if {[string match "CONFIG.*" $p]} { puts $fh "$p=[get_property $p $obj]" }
    }
}
close $fh
report_property -all $dma -file [file join $reports m2c_dma_properties.rpt]
report_property -all $ps -file [file join $reports m2c_ps7_properties.rpt]
puts "M2C_PS7_CONFIG_PASS"
puts "M2C_DMA_CONFIG_PASS"
puts "M2C_ADDRESS_MAP_PASS"
puts "M2C_CLOCK_RESET_PASS"
puts "M2C_BD_VALIDATE_PASS"
