# Candidate AN9238 physical CH1 / implementation AD1 mapping, cross-checked
# against the AX7Z020 vendor example 13. Programming remains PREPOWER-gated.
set_property PACKAGE_PIN J16 [get_ports adc_ad1_clk_o]
set_property PACKAGE_PIN F17 [get_ports {adc_ad1_data_i[0]}]
set_property PACKAGE_PIN F16 [get_ports {adc_ad1_data_i[1]}]
set_property PACKAGE_PIN J20 [get_ports {adc_ad1_data_i[2]}]
set_property PACKAGE_PIN H20 [get_ports {adc_ad1_data_i[3]}]
set_property PACKAGE_PIN G17 [get_ports {adc_ad1_data_i[4]}]
set_property PACKAGE_PIN G18 [get_ports {adc_ad1_data_i[5]}]
set_property PACKAGE_PIN H16 [get_ports {adc_ad1_data_i[6]}]
set_property PACKAGE_PIN H17 [get_ports {adc_ad1_data_i[7]}]
set_property PACKAGE_PIN H15 [get_ports {adc_ad1_data_i[8]}]
set_property PACKAGE_PIN G15 [get_ports {adc_ad1_data_i[9]}]
set_property PACKAGE_PIN K17 [get_ports {adc_ad1_data_i[10]}]
set_property PACKAGE_PIN K18 [get_ports {adc_ad1_data_i[11]}]
set_property IOSTANDARD LVCMOS33 [get_ports adc_ad1_clk_o]
set_property IOSTANDARD LVCMOS33 [get_ports {adc_ad1_data_i[*]}]
set_property IOB TRUE [get_ports {adc_ad1_data_i[*]}]

# Datasheet-only provisional interface delay: AD9238 tPD 2..6 ns. Board
# outbound/return flight time is not measured, so physical margin remains
# PHYSICAL_IO_MARGIN_UNVERIFIED and phase sweep is still required.
set adc_forward_oddr [get_cells -hier -filter {REF_NAME == ODDR && NAME =~ *u_forward_oddr}]
set adc_forward_src_pin [get_pins -of_objects $adc_forward_oddr -filter {REF_PIN_NAME == C}]
create_generated_clock -name adc_forward_port_clk -source $adc_forward_src_pin -divide_by 1 [get_ports adc_ad1_clk_o]
set_input_delay -clock adc_forward_port_clk -min 2.000 [get_ports {adc_ad1_data_i[*]}]
set_input_delay -clock adc_forward_port_clk -max 6.000 [get_ports {adc_ad1_data_i[*]}]
