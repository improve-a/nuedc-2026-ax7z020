if {![info exists ::env(HDMI_BUILD_ROOT)] || $::env(HDMI_BUILD_ROOT) eq ""} {
    error {HDMI_BUILD_ROOT required}
}
set build_root [file normalize $::env(HDMI_BUILD_ROOT)]
set hdmi [file normalize [file join [file dirname [info script]] ..]]
set repo [file normalize [file join $hdmi .. ..]]
set project_dir [file join $build_root vivado_project]
file mkdir $project_dir

create_project hdmi_colorbar_720p60 $project_dir -part xc7z020clg400-2 -force
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]
set_property ip_repo_paths [list [file join $repo work 06_g_topic_completion vendor_ip]] [current_project]
update_ip_catalog

add_files -norecurse [list \
    [file join $hdmi rtl hdmi_fixed_clock.v] \
    [file join $hdmi rtl hdmi_colorbar_timing.v]]
add_files -fileset constrs_1 -norecurse [file join $hdmi xdc hdmi_tmds.xdc]
update_compile_order -fileset sources_1

create_bd_design hdmi_colorbar_system
set ps [create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7:5.5 processing_system7_0]
source -notrace [file join $repo work 00_m0_base config ax7z020_ps7_properties.tcl]
set_property -dict $m0_ps7_properties $ps
set_property -dict [list \
    CONFIG.PCW_USE_M_AXI_GP0 {0} \
    CONFIG.PCW_FPGA_FCLK0_ENABLE {1} \
    CONFIG.PCW_FCLK_CLK0_BUF {TRUE} \
    CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ {100.0} \
    CONFIG.PCW_FCLK0_PERIPHERAL_DIVISOR0 {5} \
    CONFIG.PCW_FCLK0_PERIPHERAL_DIVISOR1 {2}] $ps

set clkgen [create_bd_cell -type module -reference hdmi_fixed_clock hdmi_fixed_clock_0]
set_property CONFIG.MODE_720P {1} $clkgen
set pattern [create_bd_cell -type module -reference hdmi_colorbar_timing hdmi_colorbar_timing_0]
set_property -dict [list \
    CONFIG.H_ACTIVE {1280} CONFIG.H_FRONT {110} CONFIG.H_SYNC {40} CONFIG.H_BACK {220} \
    CONFIG.V_ACTIVE {720} CONFIG.V_FRONT {5} CONFIG.V_SYNC {5} CONFIG.V_BACK {20} \
    CONFIG.HSYNC_POSITIVE {1} CONFIG.VSYNC_POSITIVE {1}] $pattern

set dvi [create_bd_cell -type ip -vlnv digilentinc.com:ip:rgb2dvi:1.3 rgb2dvi_0]
set_property -dict [list CONFIG.kClkRange {1} CONFIG.kGenerateSerialClk {false} CONFIG.kRstActiveHigh {false}] $dvi

make_bd_intf_pins_external [get_bd_intf_pins $ps/DDR]
set_property name DDR [get_bd_intf_ports DDR_0]
make_bd_intf_pins_external [get_bd_intf_pins $ps/FIXED_IO]
set_property name FIXED_IO [get_bd_intf_ports FIXED_IO_0]
make_bd_intf_pins_external [get_bd_intf_pins $dvi/TMDS]
set_property name TMDS [get_bd_intf_ports TMDS_0]

connect_bd_net [get_bd_pins $ps/FCLK_CLK0] \
    [get_bd_pins $clkgen/clk_100m_i]
connect_bd_net [get_bd_pins $ps/FCLK_RESET0_N] [get_bd_pins $clkgen/resetn_i]

connect_bd_net [get_bd_pins $clkgen/pixel_clk_o] [get_bd_pins $pattern/pixel_clk_i] [get_bd_pins $dvi/PixelClk]
connect_bd_net [get_bd_pins $clkgen/serial_clk_o] [get_bd_pins $dvi/SerialClk]
connect_bd_net [get_bd_pins $clkgen/locked_o] [get_bd_pins $pattern/resetn_i] [get_bd_pins $dvi/aRst_n]
connect_bd_net [get_bd_pins $pattern/rgb_o] [get_bd_pins $dvi/vid_pData]
connect_bd_net [get_bd_pins $pattern/de_o] [get_bd_pins $dvi/vid_pVDE]
connect_bd_net [get_bd_pins $pattern/hsync_o] [get_bd_pins $dvi/vid_pHSync]
connect_bd_net [get_bd_pins $pattern/vsync_o] [get_bd_pins $dvi/vid_pVSync]
validate_bd_design
save_bd_design
generate_target all [get_files [file join $project_dir hdmi_colorbar_720p60.srcs sources_1 bd hdmi_colorbar_system hdmi_colorbar_system.bd]]
make_wrapper -files [get_files [file join $project_dir hdmi_colorbar_720p60.srcs sources_1 bd hdmi_colorbar_system hdmi_colorbar_system.bd]] -top -import
set_property top hdmi_colorbar_system_wrapper [current_fileset]
update_compile_order -fileset sources_1
puts {HDMI_720P60_PROJECT_CREATE_PASS}
close_project
