`timescale 1ns/1ps

module debug_tap_replica (
    input  wire clk,
    input  wire rst_n,
    input  wire clear,
    input  wire main_fire,
    input  wire signed [17:0] main_data,
    input  wire [63:0] main_sample_index,
    output wire debug_valid,
    input  wire debug_ready,
    output wire signed [17:0] debug_data,
    output wire [63:0] debug_sample_index,
    output reg debug_drop_event
);
    reg valid_q;
    reg signed [17:0] data_q;
    reg [63:0] sample_index_q;
    wire slot_available = !valid_q || debug_ready;
    assign debug_valid = valid_q;
    assign debug_data = data_q;
    assign debug_sample_index = sample_index_q;
    always @(posedge clk) begin
        if (!rst_n || clear) begin
            valid_q <= 1'b0;
            data_q <= 18'sd0;
            sample_index_q <= 64'd0;
            debug_drop_event <= 1'b0;
        end else begin
            debug_drop_event <= main_fire && !slot_available;
            if (slot_available) begin
                valid_q <= main_fire;
                if (main_fire) begin
                    data_q <= main_data;
                    sample_index_q <= main_sample_index;
                end
            end
        end
    end
endmodule
