# Canonical AN9767@J20 mapping. PACKAGE_PIN values come from the AX7Z020
# J20 table, never from vendor example 16 (which places AN9767 on J21).
set_property PACKAGE_PIN R16 [get_ports {dac1_data_o[0]}]
set_property PACKAGE_PIN R17 [get_ports {dac1_data_o[1]}]
set_property PACKAGE_PIN N18 [get_ports {dac1_data_o[2]}]
set_property PACKAGE_PIN P19 [get_ports {dac1_data_o[3]}]
set_property PACKAGE_PIN U14 [get_ports {dac1_data_o[4]}]
set_property PACKAGE_PIN U15 [get_ports {dac1_data_o[5]}]
set_property PACKAGE_PIN T10 [get_ports {dac1_data_o[6]}]
set_property PACKAGE_PIN T11 [get_ports {dac1_data_o[7]}]
set_property PACKAGE_PIN T14 [get_ports {dac1_data_o[8]}]
set_property PACKAGE_PIN T15 [get_ports {dac1_data_o[9]}]
set_property PACKAGE_PIN T12 [get_ports {dac1_data_o[10]}]
set_property PACKAGE_PIN U12 [get_ports {dac1_data_o[11]}]
set_property PACKAGE_PIN P14 [get_ports {dac1_data_o[12]}]
set_property PACKAGE_PIN R14 [get_ports {dac1_data_o[13]}]
set_property PACKAGE_PIN P15 [get_ports dac1_wrt_o]
set_property PACKAGE_PIN P16 [get_ports dac1_clk_o]

# AN9767 DAC2 is physically connected on J20 pins 19..34. M3 does not make
# DAC2 dynamic, but drives its DATA to 0x2000 with continuous aligned CLK/WRT
# so that no AD9767 digital input is floating or unknown.
set_property PACKAGE_PIN T20 [get_ports {dac2_data_o[0]}]
set_property PACKAGE_PIN U20 [get_ports {dac2_data_o[1]}]
set_property PACKAGE_PIN T16 [get_ports {dac2_data_o[2]}]
set_property PACKAGE_PIN U17 [get_ports {dac2_data_o[3]}]
set_property PACKAGE_PIN N20 [get_ports {dac2_data_o[4]}]
set_property PACKAGE_PIN P20 [get_ports {dac2_data_o[5]}]
set_property PACKAGE_PIN V20 [get_ports {dac2_data_o[6]}]
set_property PACKAGE_PIN W20 [get_ports {dac2_data_o[7]}]
set_property PACKAGE_PIN W18 [get_ports {dac2_data_o[8]}]
set_property PACKAGE_PIN W19 [get_ports {dac2_data_o[9]}]
set_property PACKAGE_PIN T17 [get_ports {dac2_data_o[10]}]
set_property PACKAGE_PIN R18 [get_ports {dac2_data_o[11]}]
set_property PACKAGE_PIN W16 [get_ports {dac2_data_o[12]}]
set_property PACKAGE_PIN V16 [get_ports {dac2_data_o[13]}]
set_property PACKAGE_PIN P18 [get_ports dac2_wrt_o]
set_property PACKAGE_PIN N17 [get_ports dac2_clk_o]

set dac_data_ports [get_ports {dac1_data_o[*] dac2_data_o[*]}]
set dac_clock_ports [get_ports {dac1_clk_o dac1_wrt_o dac2_clk_o dac2_wrt_o}]
set_property IOSTANDARD LVCMOS33 $dac_data_ports
set_property IOSTANDARD LVCMOS33 $dac_clock_ports
set_property DRIVE 8 $dac_data_ports
set_property DRIVE 8 $dac_clock_ports
set_property SLEW SLOW $dac_data_ports
set_property SLEW FAST $dac_clock_ports
# DAC1 is the dynamic channel and its DATA launch registers must be in the IOB.
# DAC2 DATA is deliberately static 0x2000 and is optimized to constants, so an
# IOB-register request on DAC2 would be false and is intentionally omitted.
set_property IOB TRUE [get_ports {dac1_data_o[*]}]

# AD9767 datasheet: DATA setup >=2.0 ns and hold >=1.5 ns. Until measured,
# assume +/-0.5 ns worst board skew:
#   output_delay_max = setup + skew = 2.0 + 0.5 = 2.5 ns
#   output_delay_min = -(hold + skew) = -(1.5 + 0.5) = -2.0 ns
# DATA is launched on the falling edge, giving a nominal 10 ns half-cycle at
# DAC_UPDATE_HZ=50 MHz. Physical margin remains unverified on hardware.
set dac1_clk_oddr [get_cells -hier -filter {REF_NAME == ODDR && NAME =~ *u_dac1_clk_oddr}]
set dac2_clk_oddr [get_cells -hier -filter {REF_NAME == ODDR && NAME =~ *u_dac2_clk_oddr}]
create_generated_clock -name dac1_forward_port_clk -source [get_pins -of_objects $dac1_clk_oddr -filter {REF_PIN_NAME == C}] -divide_by 1 [get_ports dac1_clk_o]
create_generated_clock -name dac2_forward_port_clk -source [get_pins -of_objects $dac2_clk_oddr -filter {REF_PIN_NAME == C}] -divide_by 1 [get_ports dac2_clk_o]

set_output_delay -clock dac1_forward_port_clk -max 2.500 [get_ports {dac1_data_o[*]}]
set_output_delay -clock dac1_forward_port_clk -min -2.000 [get_ports {dac1_data_o[*]}]
set_output_delay -clock dac2_forward_port_clk -max 2.500 [get_ports {dac2_data_o[*]}]
set_output_delay -clock dac2_forward_port_clk -min -2.000 [get_ports {dac2_data_o[*]}]
