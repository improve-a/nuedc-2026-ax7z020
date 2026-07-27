`timescale 1ns/1ps

module sample_format (
    input  logic [15:0] sample_i,
    input  logic        format_signed_i,
    output logic [15:0] sample_o
);
    logic signed [12:0] centered;

    always_comb begin
        centered = $signed({1'b0,sample_i[11:0]}) - 13'sd2048;
        if (format_signed_i)
            sample_o = {{3{centered[12]}},centered};
        else
            sample_o = sample_i;
    end
endmodule
