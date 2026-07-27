`timescale 1ns/1ps

// Identical reset-polarity adapter to the implementation validated in M0.
// Kept in M2 so every formal run is self-contained without editing M0.
module reset_request_inverter (
    (* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 resetn_in RST",
       X_INTERFACE_PARAMETER = "POLARITY ACTIVE_LOW" *)
    input  wire resetn_in,
    (* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 reset_out RST",
       X_INTERFACE_PARAMETER = "POLARITY ACTIVE_HIGH" *)
    output wire reset_out
);
    assign reset_out = ~resetn_in;
endmodule
