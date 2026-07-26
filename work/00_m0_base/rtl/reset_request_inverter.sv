`timescale 1ns/1ps

module reset_request_inverter (
    input  wire resetn_in,
    (* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 reset_out RST",
       X_INTERFACE_PARAMETER = "POLARITY ACTIVE_HIGH" *)
    output wire reset_out
);
    assign reset_out = ~resetn_in;
endmodule
