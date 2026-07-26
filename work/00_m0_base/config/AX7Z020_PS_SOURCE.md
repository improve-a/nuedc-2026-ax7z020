# AX7Z020 PS Configuration Source

Conclusion: PS7_SOURCE_FIDELITY_PASS. M0 uses explicit PS7 configuration only from course_s1/course_s1/07_ps_axi_gpio. No student project or second vendor example was used.

- Project: D:\FPGA\AX7Z020\course_s1\course_s1\07_ps_axi_gpio\ps_axi_gpio.xpr
- Block Design: D:\FPGA\AX7Z020\course_s1\course_s1\07_ps_axi_gpio\ps_axi_gpio.srcs\sources_1\bd\design_1\design_1.bd
- Preferred extraction source: D:\FPGA\AX7Z020\course_s1\course_s1\07_ps_axi_gpio\ps_axi_gpio.srcs\sources_1\bd\design_1\hw_handoff\design_1_bd.tcl (existing write_bd_tcl/hw_handoff output)
- Original part: xc7z020clg400-2
- Original BD: design_1
- Original PS7 instance: processing_system7_0
- PS7 VLNV: xilinx.com:ip:processing_system7:5.5
- Explicit CONFIG.PCW_* property count: 803
- DDR: DDR 3, 32 Bit, part MT41J256M16 RE-125, 533.333333 MHz
- MIO banks: Bank 0 LVCMOS 3.3V; Bank 1 LVCMOS 1.8V
- UART: UART1=1, MIO 48 .. 49, 115200 baud
- FCLK0: enable=1, port=1, 50 MHz
- FCLK_RESET0_N: port=1
- M_AXI_GP0: enable=1; the Zynq-7000 PS GP0 interface is 32-bit and is checked again on the new BD interface.

M0 is a minimal PL control plane that preserves the complete official board-level PS/MIO preset. The M0 software uses UART1, FCLK0, FCLK_RESET0_N, M_AXI_GP0, and OCM; other enabled PS peripherals in the preset are not used by M0 software.

Evidence boundary: only the three specified files in the same official project were inspected. The vendor directory was not opened, saved, upgraded, or written by Vivado.