`timescale 1ns/1ps

// Fixed clock source for the direct HDMI test pattern.
// MODE_720P = 1: 100 MHz -> 371.25 MHz -> BUFR / 5 = 74.25 MHz exactly.
// MODE_720P = 0: 100 MHz -> 200.00 MHz -> BUFR / 5 = 40.00 MHz exactly.
module hdmi_fixed_clock #(
    parameter integer MODE_720P = 1
) (
    input  wire clk_100m_i,
    input  wire resetn_i,
    output wire pixel_clk_o,
    output wire serial_clk_o,
    output wire locked_o
);
    wire serial_raw;
    wire feedback_raw;
    wire feedback_buf;
    wire mmcm_locked;

    generate
        if (MODE_720P != 0) begin : g_720p60
            // VCO = 100 / 5 * 37.125 = 742.5 MHz.
            // CLKOUT0 = 742.5 / 2 = 371.25 MHz.
            MMCME2_BASE #(
                .BANDWIDTH("OPTIMIZED"),
                .CLKIN1_PERIOD(10.000),
                .DIVCLK_DIVIDE(5),
                .CLKFBOUT_MULT_F(37.125),
                .CLKFBOUT_PHASE(0.000),
                .CLKOUT0_DIVIDE_F(2.000),
                .CLKOUT0_PHASE(0.000),
                .CLKOUT0_DUTY_CYCLE(0.500),
                .STARTUP_WAIT("FALSE")
            ) u_mmcm (
                .CLKIN1(clk_100m_i),
                .RST(~resetn_i),
                .PWRDWN(1'b0),
                .CLKFBIN(feedback_buf),
                .CLKFBOUT(feedback_raw),
                .LOCKED(mmcm_locked),
                .CLKOUT0(serial_raw),
                .CLKOUT0B(),
                .CLKOUT1(),
                .CLKOUT1B(),
                .CLKOUT2(),
                .CLKOUT2B(),
                .CLKOUT3(),
                .CLKOUT3B(),
                .CLKOUT4(),
                .CLKOUT5(),
                .CLKOUT6()
            );
        end else begin : g_800x600
            // VCO = 100 / 1 * 10 = 1000 MHz.
            // CLKOUT0 = 1000 / 5 = 200 MHz.
            MMCME2_BASE #(
                .BANDWIDTH("OPTIMIZED"),
                .CLKIN1_PERIOD(10.000),
                .DIVCLK_DIVIDE(1),
                .CLKFBOUT_MULT_F(10.000),
                .CLKFBOUT_PHASE(0.000),
                .CLKOUT0_DIVIDE_F(5.000),
                .CLKOUT0_PHASE(0.000),
                .CLKOUT0_DUTY_CYCLE(0.500),
                .STARTUP_WAIT("FALSE")
            ) u_mmcm (
                .CLKIN1(clk_100m_i),
                .RST(~resetn_i),
                .PWRDWN(1'b0),
                .CLKFBIN(feedback_buf),
                .CLKFBOUT(feedback_raw),
                .LOCKED(mmcm_locked),
                .CLKOUT0(serial_raw),
                .CLKOUT0B(),
                .CLKOUT1(),
                .CLKOUT1B(),
                .CLKOUT2(),
                .CLKOUT2B(),
                .CLKOUT3(),
                .CLKOUT3B(),
                .CLKOUT4(),
                .CLKOUT5(),
                .CLKOUT6()
            );
        end
    endgenerate

    // The matching Digilent axi_dynclk feeds CLKFBOUT straight back to
    // CLKFBIN because no reference/output phase relationship is required.
    // Keeping the same topology also avoids mixing BUFG feedback with BUFIO
    // output buffering.
    assign feedback_buf = feedback_raw;

    // Match the known-good Digilent clock topology used by rgb2dvi:
    // BUFIO supplies the 5x serializer clock and BUFR derives the pixel clock.
    BUFIO u_serial_bufio (
        .I(serial_raw),
        .O(serial_clk_o)
    );

    BUFR #(
        .BUFR_DIVIDE("5"),
        .SIM_DEVICE("7SERIES")
    ) u_pixel_bufr (
        .I(serial_raw),
        .CE(1'b1),
        .CLR(~mmcm_locked),
        .O(pixel_clk_o)
    );

    assign locked_o = mmcm_locked;
endmodule
