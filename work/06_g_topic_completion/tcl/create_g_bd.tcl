set g [file normalize [file join [file dirname [info script]] ..]]
set repo [file normalize [file join $g .. ..]]
source [file join $g coeffs g_r20_q17_vector.tcl]
create_bd_design g_system

set ps [create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7:5.5 processing_system7_0]
source -notrace [file join $repo work 00_m0_base config ax7z020_ps7_properties.tcl]
set_property -dict $m0_ps7_properties $ps
set_property -dict [list \
    CONFIG.PCW_USE_S_AXI_HP0 {1} \
    CONFIG.PCW_USE_S_AXI_HP1 {1} \
    CONFIG.PCW_EN_CLK1_PORT {1} \
    CONFIG.PCW_FPGA_FCLK1_ENABLE {1} \
    CONFIG.PCW_FPGA1_PERIPHERAL_FREQMHZ {100.0}] $ps

set c0 [create_bd_cell -type ip -vlnv xilinx.com:ip:xlconstant:1.1 const_zero_0]
set_property -dict [list CONFIG.CONST_VAL {0} CONFIG.CONST_WIDTH {1}] $c0
set c1 [create_bd_cell -type ip -vlnv xilinx.com:ip:xlconstant:1.1 const_one_0]
set_property -dict [list CONFIG.CONST_VAL {1} CONFIG.CONST_WIDTH {1}] $c1
set inv [create_bd_cell -type module -reference reset_request_inverter resetn_inverter_0]
set rst50 [create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 rst_50m]
set_property CONFIG.C_AUX_RESET_HIGH {1} $rst50
set rst100 [create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 rst_100m]
set_property CONFIG.C_AUX_RESET_HIGH {1} $rst100

set gp [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:2.1 gp0_control_interconnect]
set_property -dict [list CONFIG.NUM_SI {1} CONFIG.NUM_MI {10}] $gp
set hp0 [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:2.1 hp0_acquisition_interconnect]
set_property -dict [list CONFIG.NUM_SI {3} CONFIG.NUM_MI {1}] $hp0
set hp1 [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:2.1 hp1_video_interconnect]
set_property -dict [list CONFIG.NUM_SI {1} CONFIG.NUM_MI {1}] $hp1

set dma_raw [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_dma:7.1 axi_dma_raw]
set_property -dict [list CONFIG.c_include_sg {0} CONFIG.c_include_mm2s {0} CONFIG.c_include_s2mm {1} CONFIG.c_sg_length_width {23} CONFIG.c_include_s2mm_dre {0}] $dma_raw
set dma_filter [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_dma:7.1 axi_dma_filter]
set_property -dict [list CONFIG.c_include_sg {0} CONFIG.c_include_mm2s {0} CONFIG.c_include_s2mm {1} CONFIG.c_sg_length_width {23} CONFIG.c_include_s2mm_dre {0}] $dma_filter
set dma_fft [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_dma:7.1 axi_dma_fft]
set_property -dict [list CONFIG.c_include_sg {0} CONFIG.c_include_mm2s {0} CONFIG.c_include_s2mm {1} CONFIG.c_sg_length_width {23} CONFIG.c_include_s2mm_dre {0}] $dma_fft

set m2ip [create_bd_cell -type ip -vlnv user.org:user:m2_stream_subsystem:1.0 m2_stream_subsystem_0]
set m3ip [create_bd_cell -type ip -vlnv user.org:user:m3_top:1.0 m3_top_0]
set_property -dict [list CONFIG.M4_EXTERNAL_ENABLE {1} CONFIG.MAX_SAMPLES {164160}] $m3ip
set m4ip [create_bd_cell -type ip -vlnv user.org:user:m4_stream_subsystem:1.0 m4_stream_subsystem_0]
set_property CONFIG.MAX_SAMPLES {164160} $m4ip

set raw_bcast [create_bd_cell -type ip -vlnv xilinx.com:ip:axis_broadcaster:1.1 raw_axis_broadcaster]
set_property -dict [list CONFIG.NUM_MI {2} CONFIG.S_TDATA_NUM_BYTES {4}] $raw_bcast
set fir_in [create_bd_cell -type module -reference g_fir_input_adapter g_fir_input_adapter_0]
set fir [create_bd_cell -type ip -vlnv xilinx.com:ip:fir_compiler:7.2 g_r20_fir_0]
set_property -dict [list \
    CONFIG.Clock_Frequency {50.0} CONFIG.Sample_Frequency {50.0} \
    CONFIG.Filter_Type {Decimation} CONFIG.Rate_Change_Type {Integer} CONFIG.Decimation_Rate {20} \
    CONFIG.Number_Channels {1} CONFIG.Data_Sign {Signed} CONFIG.Data_Width {18} CONFIG.Data_Fractional_Bits {0} \
    CONFIG.CoefficientSource {Vector} CONFIG.Coefficient_Sign {Signed} CONFIG.Coefficient_Width {18} \
    CONFIG.CoefficientVector $::g_r20_coeff_vector CONFIG.Coefficient_Structure {Symmetric} \
    CONFIG.Quantization {Integer_Coefficients} CONFIG.Output_Rounding_Mode {Full_Precision} \
    CONFIG.Optimization_Goal {Area} CONFIG.Has_ARESETn {true} CONFIG.M_DATA_Has_TREADY {true} \
    CONFIG.S_DATA_Has_FIFO {true} CONFIG.DATA_Has_TLAST {Packet_Framing} CONFIG.Reset_Data_Vector {true}] $fir
set fanout [create_bd_cell -type module -reference g_fir_output_fanout g_fir_output_fanout_0]
set fft_gate [create_bd_cell -type module -reference g_fft_config_gate g_fft_config_gate_0]
set fft [create_bd_cell -type ip -vlnv xilinx.com:ip:xfft:9.1 g_fft_8192_0]
set_property -dict [list CONFIG.transform_length {8192} \
    CONFIG.implementation_options {radix_4_burst_io} CONFIG.input_width {24} CONFIG.phase_factor_width {24} \
    CONFIG.scaling_options {block_floating_point} CONFIG.rounding_modes {convergent_rounding} \
    CONFIG.output_ordering {natural_order} CONFIG.throttle_scheme {nonrealtime} CONFIG.target_clock_frequency {50} \
    CONFIG.xk_index {false} CONFIG.aresetn {true}] $fft
set fft_pack [create_bd_cell -type module -reference g_fft_output_packer g_fft_output_packer_0]

set vdma [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_vdma:6.3 axi_vdma_display]
set_property -dict [list CONFIG.c_include_mm2s_dre {1} CONFIG.c_include_s2mm {0} CONFIG.c_m_axis_mm2s_tdata_width {24} \
    CONFIG.c_mm2s_genlock_mode {1} CONFIG.c_mm2s_linebuffer_depth {4096} CONFIG.c_mm2s_max_burst_length {16} CONFIG.c_num_fstores {2}] $vdma
set dynclk [create_bd_cell -type ip -vlnv digilentinc.com:ip:axi_dynclk:1.0 axi_dynclk_0]
set video_clk_buf [create_bd_cell -type module -reference g_video_clock_buffer g_video_clock_buffer_0]
set hdmi_clk [create_bd_cell -type module -reference hdmi_fixed_clock hdmi_fixed_clock_0]
set vtc [create_bd_cell -type ip -vlnv xilinx.com:ip:v_tc:6.1 v_tc_0]
set_property -dict [list CONFIG.enable_detection {false} CONFIG.horizontal_blank_generation {true} CONFIG.vertical_blank_generation {true}] $vtc
set vout [create_bd_cell -type ip -vlnv xilinx.com:ip:v_axi4s_vid_out:4.0 v_axi4s_vid_out_0]
set_property -dict [list CONFIG.C_ADDR_WIDTH {11} CONFIG.C_HAS_ASYNC_CLK {1} CONFIG.C_VTG_MASTER_SLAVE {1}] $vout
set dvi [create_bd_cell -type ip -vlnv digilentinc.com:ip:rgb2dvi:1.3 rgb2dvi_0]
set_property -dict [list CONFIG.kClkRange {1} CONFIG.kGenerateSerialClk {false} CONFIG.kRstActiveHigh {false}] $dvi
set keys [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_gpio:2.0 axi_gpio_keys]
set_property -dict [list CONFIG.C_GPIO_WIDTH {3} CONFIG.C_ALL_INPUTS {1} CONFIG.C_INTERRUPT_PRESENT {0}] $keys
set irqcat [create_bd_cell -type ip -vlnv xilinx.com:ip:xlconcat:2.1 irq_concat]
set_property CONFIG.NUM_PORTS {7} $irqcat

# External ports: retain the frozen M3 physical I/O and reuse official HDMI/key pins.
make_bd_intf_pins_external [get_bd_intf_pins $ps/DDR]; set_property name DDR [get_bd_intf_ports DDR_0]
make_bd_intf_pins_external [get_bd_intf_pins $ps/FIXED_IO]; set_property name FIXED_IO [get_bd_intf_ports FIXED_IO_0]
make_bd_pins_external [get_bd_pins $m3ip/adc_ad1_data_i]; set_property name adc_ad1_data_i [get_bd_ports adc_ad1_data_i_0]
make_bd_pins_external [get_bd_pins $m3ip/adc_ad1_clk_o]; set_property name adc_ad1_clk_o [get_bd_ports adc_ad1_clk_o_0]
foreach port {dac1_data_o dac1_clk_o dac1_wrt_o dac2_data_o dac2_clk_o dac2_wrt_o} {
    make_bd_pins_external [get_bd_pins $m3ip/$port]; set_property name $port [get_bd_ports ${port}_0]
}
make_bd_intf_pins_external [get_bd_intf_pins $dvi/TMDS]; set_property name TMDS [get_bd_intf_ports TMDS_0]
make_bd_intf_pins_external [get_bd_intf_pins $keys/GPIO]; set_property name keys [get_bd_intf_ports GPIO_0]

# Frozen acquisition/control path with raw stream broadcasting.
connect_bd_intf_net [get_bd_intf_pins $ps/M_AXI_GP0] [get_bd_intf_pins $gp/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins $m2ip/M_AXIS] [get_bd_intf_pins $m3ip/S_AXIS_M1]
connect_bd_intf_net [get_bd_intf_pins $m3ip/M_AXIS_M4] [get_bd_intf_pins $m4ip/S_AXIS_CANONICAL]
connect_bd_intf_net [get_bd_intf_pins $m4ip/M_AXIS_PACKET] [get_bd_intf_pins $raw_bcast/S_AXIS]
connect_bd_intf_net [get_bd_intf_pins $raw_bcast/M00_AXIS] [get_bd_intf_pins $m3ip/S_AXIS_M4_PACKET]
connect_bd_intf_net [get_bd_intf_pins $m3ip/M_AXIS] [get_bd_intf_pins $dma_raw/S_AXIS_S2MM]
foreach {m3pin m4pin} {
    M_AXIS_M4_SAMPLE_INDEX S_AXIS_CANONICAL_SAMPLE_INDEX M_AXIS_M4_SOURCE_ID S_AXIS_CANONICAL_SOURCE_ID
    M_AXIS_M4_M3_CONFIG_VERSION S_AXIS_CANONICAL_M3_CONFIG_VERSION m4_capture_start_o capture_start_i
    m4_capture_abort_o capture_abort_i m4_soft_reset_o soft_reset_i m4_requested_samples_o requested_samples_i
    m4_producer_active_o producer_active_i m4_producer_done_o producer_done_i m4_producer_fatal_o producer_fatal_i
} {connect_bd_net [get_bd_pins $m3ip/$m3pin] [get_bd_pins $m4ip/$m4pin]}
foreach {m4pin m3pin} {packetizer_busy_o m4_packetizer_busy_i packetizer_done_o m4_packetizer_done_i packetizer_fatal_o m4_packetizer_fatal_i packetizer_error_o m4_packetizer_error_i samples_sent_o m4_samples_sent_i} {
    connect_bd_net [get_bd_pins $m4ip/$m4pin] [get_bd_pins $m3ip/$m3pin]
}
connect_bd_net [get_bd_pins $m2ip/dbg_busy_o] [get_bd_pins $m3ip/m1_busy_i]
connect_bd_net [get_bd_pins $c0/dout] [get_bd_pins $m3ip/dma_active_i]

# M01 broadcaster output -> R20 FIR -> held two-way fanout.  Connect complete
# AXI4-Stream interfaces instead of reaching into Xilinx IP interface members;
# the latter are not exposed as scalar BD pins by Vivado 2019.1.
connect_bd_intf_net [get_bd_intf_pins $raw_bcast/M01_AXIS] [get_bd_intf_pins $fir_in/s_axis]
connect_bd_intf_net [get_bd_intf_pins $fir_in/m_axis] [get_bd_intf_pins $fir/S_AXIS_DATA]
connect_bd_intf_net [get_bd_intf_pins $fir/M_AXIS_DATA] [get_bd_intf_pins $fanout/s_axis]
connect_bd_intf_net [get_bd_intf_pins $fanout/m_axis_sample] [get_bd_intf_pins $dma_filter/S_AXIS_S2MM]
connect_bd_intf_net [get_bd_intf_pins $fanout/m_axis_fft] [get_bd_intf_pins $fft_gate/s_axis]
connect_bd_intf_net [get_bd_intf_pins $fft_gate/m_axis] [get_bd_intf_pins $fft/S_AXIS_DATA]
connect_bd_intf_net [get_bd_intf_pins $fft_gate/m_axis_config] [get_bd_intf_pins $fft/S_AXIS_CONFIG]
connect_bd_intf_net [get_bd_intf_pins $fft/M_AXIS_DATA] [get_bd_intf_pins $fft_pack/s_axis]
connect_bd_intf_net [get_bd_intf_pins $fft_pack/m_axis] [get_bd_intf_pins $dma_fft/S_AXIS_S2MM]
connect_bd_net [get_bd_pins $c1/dout] [get_bd_pins $fft/m_axis_status_tready]

# DDR ports: acquisition on HP0, display on independent HP1.
connect_bd_intf_net [get_bd_intf_pins $dma_raw/M_AXI_S2MM] [get_bd_intf_pins $hp0/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins $dma_filter/M_AXI_S2MM] [get_bd_intf_pins $hp0/S01_AXI]
connect_bd_intf_net [get_bd_intf_pins $dma_fft/M_AXI_S2MM] [get_bd_intf_pins $hp0/S02_AXI]
connect_bd_intf_net [get_bd_intf_pins $hp0/M00_AXI] [get_bd_intf_pins $ps/S_AXI_HP0]
connect_bd_intf_net [get_bd_intf_pins $vdma/M_AXI_MM2S] [get_bd_intf_pins $hp1/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins $hp1/M00_AXI] [get_bd_intf_pins $ps/S_AXI_HP1]

# Official ALINX HDMI route.
connect_bd_intf_net [get_bd_intf_pins $vdma/M_AXIS_MM2S] [get_bd_intf_pins $vout/video_in]
connect_bd_intf_net [get_bd_intf_pins $vtc/vtiming_out] [get_bd_intf_pins $vout/vtiming_in]
connect_bd_intf_net [get_bd_intf_pins $vout/vid_io_out] [get_bd_intf_pins $dvi/RGB]
# Keep axi_dynclk and its register map so the accepted PS ELF retains the
# original hardware contract.  Its outputs are deliberately not used by the
# video path: the fixed source supplies exact CEA-861 74.25/371.25 MHz clocks.
connect_bd_net [get_bd_pins $hdmi_clk/locked_o] [get_bd_pins $dvi/aRst_n]
connect_bd_net [get_bd_pins $hdmi_clk/serial_clk_o] [get_bd_pins $dvi/SerialClk]
connect_bd_net [get_bd_pins $hdmi_clk/pixel_clk_o] [get_bd_pins $dvi/PixelClk] [get_bd_pins $vout/vid_io_out_clk] [get_bd_pins $vtc/clk]

# GP0 register map.
set controls [list $m2ip $m3ip $dma_raw $m4ip $dma_filter $dma_fft $vdma $dynclk $vtc $keys]
for {set i 0} {$i < [llength $controls]} {incr i} {
    set cell [lindex $controls $i]
    set bus [expr {$cell eq $dynclk ? "s00_axi" : ($cell eq $vtc ? "ctrl" : ($cell eq $keys ? "S_AXI" : ($cell in [list $m2ip $m3ip $m4ip] ? "S_AXI" : "S_AXI_LITE")))}]
    connect_bd_intf_net [get_bd_intf_pins $gp/M0${i}_AXI] [get_bd_intf_pins $cell/$bus]
}
foreach {cell bus offset} [list \
    $m2ip S_AXI 0x43C00000 $m3ip S_AXI 0x43C10000 $dma_raw S_AXI_LITE 0x40400000 $m4ip S_AXI 0x43C20000 \
    $dma_filter S_AXI_LITE 0x40410000 $dma_fft S_AXI_LITE 0x40420000 $vdma S_AXI_LITE 0x43000000 \
    $dynclk s00_axi 0x43C30000 $vtc ctrl 0x43C40000 $keys S_AXI 0x41200000] {
    set seg [get_bd_addr_segs $cell/$bus/*]
    assign_bd_address -offset $offset -range 64K -target_address_space [get_bd_addr_spaces $ps/Data] $seg
}
assign_bd_address [get_bd_addr_segs $ps/S_AXI_HP0/HP0_DDR_LOWOCM]
assign_bd_address [get_bd_addr_segs $ps/S_AXI_HP1/HP1_DDR_LOWOCM]

# Interrupts are fixed and documented for the PS application.
foreach {pin source} [list In0 $dma_raw/s2mm_introut In1 $m3ip/m3_irq_o In2 $m4ip/m4_irq_o In3 $dma_filter/s2mm_introut In4 $dma_fft/s2mm_introut In5 $vdma/mm2s_introut In6 $vtc/irq] {
    connect_bd_net [get_bd_pins $irqcat/$pin] [get_bd_pins $source]
}
connect_bd_net [get_bd_pins $irqcat/dout] [get_bd_pins $ps/IRQ_F2P]

# 50 MHz acquisition/control domain.
set f50 [get_bd_pins $ps/FCLK_CLK0]
set pins50 [list $ps/M_AXI_GP0_ACLK $ps/S_AXI_HP0_ACLK $gp/ACLK $gp/S00_ACLK $hp0/ACLK $hp0/M00_ACLK \
    $m2ip/S_AXI_ACLK $m3ip/S_AXI_ACLK $m4ip/S_AXI_ACLK $dma_raw/s_axi_lite_aclk $dma_raw/m_axi_s2mm_aclk \
    $dma_filter/s_axi_lite_aclk $dma_filter/m_axi_s2mm_aclk $dma_fft/s_axi_lite_aclk $dma_fft/m_axi_s2mm_aclk \
    $raw_bcast/aclk $fir_in/aclk $fir/aclk $fanout/aclk $fft_gate/aclk $fft/aclk $fft_pack/aclk \
    $vdma/s_axi_lite_aclk $dynclk/s00_axi_aclk $dynclk/REF_CLK_I $vtc/s_axi_aclk $keys/s_axi_aclk $rst50/slowest_sync_clk]
for {set i 0} {$i < 10} {incr i} {lappend pins50 $gp/M0${i}_ACLK $gp/M0${i}_ARESETN}
foreach pin [list $hp0/S00_ACLK $hp0/S01_ACLK $hp0/S02_ACLK] {lappend pins50 $pin}
foreach pin $pins50 {if {[string match *ARESETN $pin]} {continue}; connect_bd_net $f50 [get_bd_pins $pin]}

# 100 MHz independent video memory/stream domain.  Explicitly buffer FCLK1 so
# VDMA, the video FIFO and the fixed HDMI MMCM share one low-skew clock tree.
set f100_raw [get_bd_pins $ps/FCLK_CLK1]
connect_bd_net $f100_raw [get_bd_pins $video_clk_buf/clk_i]
set f100 [get_bd_pins $video_clk_buf/clk_o]
foreach pin [list $ps/S_AXI_HP1_ACLK $hp1/ACLK $hp1/S00_ACLK $hp1/M00_ACLK $vdma/m_axi_mm2s_aclk $vdma/m_axis_mm2s_aclk $vout/aclk $rst100/slowest_sync_clk] {
    connect_bd_net $f100 [get_bd_pins $pin]
}
connect_bd_net $f100 [get_bd_pins $hdmi_clk/clk_100m_i]

connect_bd_net [get_bd_pins $ps/FCLK_RESET0_N] [get_bd_pins $inv/resetn_in] [get_bd_pins $hdmi_clk/resetn_i]
connect_bd_net [get_bd_pins $inv/reset_out] [get_bd_pins $rst50/ext_reset_in] [get_bd_pins $rst100/ext_reset_in]
connect_bd_net [get_bd_pins $c0/dout] [get_bd_pins $rst50/aux_reset_in] [get_bd_pins $rst50/mb_debug_sys_rst] [get_bd_pins $rst100/aux_reset_in] [get_bd_pins $rst100/mb_debug_sys_rst]
connect_bd_net [get_bd_pins $c1/dout] [get_bd_pins $rst50/dcm_locked] [get_bd_pins $rst100/dcm_locked]
set r50i [get_bd_pins $rst50/interconnect_aresetn]
connect_bd_net $r50i [get_bd_pins $gp/ARESETN] [get_bd_pins $gp/S00_ARESETN] [get_bd_pins $hp0/ARESETN] [get_bd_pins $hp0/S00_ARESETN] [get_bd_pins $hp0/S01_ARESETN] [get_bd_pins $hp0/S02_ARESETN] [get_bd_pins $hp0/M00_ARESETN]
for {set i 0} {$i < 10} {incr i} {connect_bd_net $r50i [get_bd_pins $gp/M0${i}_ARESETN]}
set r50p [get_bd_pins $rst50/peripheral_aresetn]
connect_bd_net $r50p [get_bd_pins $m2ip/S_AXI_ARESETN] [get_bd_pins $m3ip/S_AXI_ARESETN] [get_bd_pins $m4ip/S_AXI_ARESETN] \
    [get_bd_pins $dma_raw/axi_resetn] [get_bd_pins $dma_filter/axi_resetn] [get_bd_pins $dma_fft/axi_resetn] \
    [get_bd_pins $raw_bcast/aresetn] [get_bd_pins $fir_in/aresetn] [get_bd_pins $fir/aresetn] [get_bd_pins $fanout/aresetn] \
    [get_bd_pins $fft_gate/aresetn] [get_bd_pins $fft/aresetn] [get_bd_pins $fft_pack/aresetn] [get_bd_pins $vdma/axi_resetn] \
    [get_bd_pins $dynclk/s00_axi_aresetn] [get_bd_pins $vtc/s_axi_aresetn] [get_bd_pins $keys/s_axi_aresetn]
set r100i [get_bd_pins $rst100/interconnect_aresetn]
connect_bd_net $r100i [get_bd_pins $hp1/ARESETN] [get_bd_pins $hp1/S00_ARESETN] [get_bd_pins $hp1/M00_ARESETN]

validate_bd_design
save_bd_design
puts {G_BD_VALIDATE_PASS}
puts {G_ADDRESS_MAP_PASS}
puts {G_R20_FFT_HDMI_TOPOLOGY_PASS}
