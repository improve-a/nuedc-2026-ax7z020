`timescale 1ns/1ps

// One explicit global buffer for the complete 100 MHz G-topic video stream
// domain.  Without this buffer the PS FCLK1 net reaches more than 2000 loads
// directly and can acquire several nanoseconds of clock skew between VDMA and
// the AXI4-Stream-to-video asynchronous FIFO write port.
module g_video_clock_buffer (
    (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 clk_i CLK" *)
    (* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME clk_i, FREQ_HZ 100000000, PHASE 0.000, CLK_DOMAIN g_video_fclk1_raw" *)
    input  wire clk_i,
    (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 clk_o CLK" *)
    (* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME clk_o, FREQ_HZ 100000000, PHASE 0.000, CLK_DOMAIN g_video_fclk1_bufg" *)
    output wire clk_o
);
    BUFG u_bufg (
        .I(clk_i),
        .O(clk_o)
    );
endmodule
