`timescale 1ns/1ps

module adc_clocking (
    input  logic ref_clk_i,
    input  logic reset_i,
    output logic adc_capture_clk_o,
    output logic adc_forward_clk_o,
    output logic locked_o
);
    wire clkfb_raw,clkfb_buf,clk_capture_raw,clk_forward_raw;
    wire clk_capture,clk_forward;

    MMCME2_BASE #(
        .BANDWIDTH("OPTIMIZED"),.CLKIN1_PERIOD(20.000),.DIVCLK_DIVIDE(1),
        .CLKFBOUT_MULT_F(20.000),.CLKFBOUT_PHASE(0.000),
        .CLKOUT0_DIVIDE_F(20.000),.CLKOUT0_PHASE(0.000),.CLKOUT0_DUTY_CYCLE(0.500),
        .CLKOUT1_DIVIDE(20),.CLKOUT1_PHASE(0.000),.CLKOUT1_DUTY_CYCLE(0.500),
        .STARTUP_WAIT("FALSE")
    ) u_mmcm (
        .CLKIN1(ref_clk_i),.RST(reset_i),.PWRDWN(1'b0),
        .CLKFBIN(clkfb_buf),.CLKFBOUT(clkfb_raw),.LOCKED(locked_o),
        .CLKOUT0(clk_capture_raw),.CLKOUT0B(),.CLKOUT1(clk_forward_raw),.CLKOUT1B(),
        .CLKOUT2(),.CLKOUT2B(),.CLKOUT3(),.CLKOUT3B(),.CLKOUT4(),.CLKOUT5(),.CLKOUT6()
    );
    BUFG u_fb(.I(clkfb_raw),.O(clkfb_buf));
    BUFG u_capture(.I(clk_capture_raw),.O(clk_capture));
    BUFG u_forward(.I(clk_forward_raw),.O(clk_forward));
    assign adc_capture_clk_o=clk_capture;

    ODDR #(.DDR_CLK_EDGE("SAME_EDGE"),.INIT(1'b0),.SRTYPE("ASYNC")) u_forward_oddr (
        .Q(adc_forward_clk_o),.C(clk_forward),.CE(locked_o),
        .D1(1'b1),.D2(1'b0),.R(reset_i),.S(1'b0)
    );
endmodule
