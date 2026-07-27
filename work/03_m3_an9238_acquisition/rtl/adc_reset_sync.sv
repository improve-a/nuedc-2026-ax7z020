`timescale 1ns/1ps

module adc_reset_sync (
    input  logic clk_i,
    input  logic lock_i,
    output logic reset_o
);
    // INIT keeps reset asserted from configuration. Once the MMCM output
    // starts toggling, an unlocked clock synchronously reasserts all stages;
    // three consecutive locked edges are required for release. No LUT drives
    // an asynchronous preset/clear pin.
    (* ASYNC_REG="TRUE" *) logic [2:0] sync_q = 3'b111;
    always_ff @(posedge clk_i) begin
        if(!lock_i)sync_q<=3'b111;
        else sync_q<={sync_q[1:0],1'b0};
    end
    assign reset_o=sync_q[2];
endmodule
