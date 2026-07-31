# HDMI constraints copied from the matching ALINX AX7Z020 official
# course_s1/10_vdma_hdmi_out example.  The negative TMDS pins are dedicated
# differential mates of the constrained positive package pins.
set_property IOSTANDARD TMDS_33 [get_ports TMDS_clk_n]
set_property PACKAGE_PIN U13 [get_ports TMDS_clk_p]
set_property IOSTANDARD TMDS_33 [get_ports TMDS_clk_p]
set_property IOSTANDARD TMDS_33 [get_ports {TMDS_data_n[0]}]
set_property PACKAGE_PIN W14 [get_ports {TMDS_data_p[0]}]
set_property IOSTANDARD TMDS_33 [get_ports {TMDS_data_p[0]}]
set_property IOSTANDARD TMDS_33 [get_ports {TMDS_data_n[1]}]
set_property PACKAGE_PIN Y18 [get_ports {TMDS_data_p[1]}]
set_property IOSTANDARD TMDS_33 [get_ports {TMDS_data_p[1]}]
set_property IOSTANDARD TMDS_33 [get_ports {TMDS_data_n[2]}]
set_property PACKAGE_PIN Y16 [get_ports {TMDS_data_p[2]}]
set_property IOSTANDARD TMDS_33 [get_ports {TMDS_data_p[2]}]

# KEY1/KEY2 are traced to matching AX7Z020 vendor XDC examples:
# course_s2_sdk/09_freeos_test/top.xdc and 16_ad9767_sg_dma/system.xdc.
# KEY3 is traced to course_s1/11_linux_base/key.xdc and the AX7Z020
# development-board schematic, PDF page 11 (active-low, 10 kohm pull-up).
set_property PACKAGE_PIN M15 [get_ports {keys_tri_i[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {keys_tri_i[0]}]
set_property PACKAGE_PIN M14 [get_ports {keys_tri_i[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {keys_tri_i[1]}]
set_property PACKAGE_PIN L17 [get_ports {keys_tri_i[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {keys_tri_i[2]}]

# Mechanical keys are asynchronous control inputs.  AXI GPIO enables its
# internal input synchronizer; exclude the board-level arrival path before
# that synchronizer rather than inventing an input delay against FCLK0.
set_false_path -from [get_ports {keys_tri_i[*]}]
