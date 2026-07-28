`timescale 1ns/1ps

// Bundled-data request/ack snapshot. Source data is captured before the ack
// crosses back; the held bus then has two destination settling stages.
module cdc_snapshot #(
    parameter integer WIDTH=128
) (
    input  logic             src_clk,
    input  logic             src_rst,
    input  logic [WIDTH-1:0] src_data_i,
    input  logic             dst_clk,
    input  logic             dst_rst,
    input  logic             dst_request_i,
    output logic             dst_busy_o,
    output logic             dst_valid_o,
    output logic [WIDTH-1:0] dst_data_o
);
    logic req_toggle_q;
    (* ASYNC_REG="TRUE" *) logic [1:0] req_sync_q;
    logic req_seen_q;
    logic ack_toggle_q;
    logic [WIDTH-1:0] src_hold_q;
    (* ASYNC_REG="TRUE" *) logic [1:0] ack_sync_q;
    (* ASYNC_REG="TRUE" *) logic [WIDTH-1:0] data_sync1_q,data_sync2_q;

    always_ff @(posedge dst_clk) begin
        if(dst_rst) begin
            req_toggle_q<=0;ack_sync_q<=0;data_sync1_q<='0;data_sync2_q<='0;
            dst_busy_o<=0;dst_valid_o<=0;dst_data_o<='0;
        end else begin
            dst_valid_o<=0;
            ack_sync_q<={ack_sync_q[0],ack_toggle_q};
            data_sync1_q<=src_hold_q;
            data_sync2_q<=data_sync1_q;
            if(dst_request_i&&!dst_busy_o) begin req_toggle_q<=~req_toggle_q;dst_busy_o<=1;end
            if(dst_busy_o&&(ack_sync_q[1]==req_toggle_q)) begin
                dst_data_o<=data_sync2_q;dst_valid_o<=1;dst_busy_o<=0;
            end
        end
    end

    always_ff @(posedge src_clk) begin
        if(src_rst) begin req_sync_q<=0;req_seen_q<=0;ack_toggle_q<=0;src_hold_q<='0;end
        else begin
            req_sync_q<={req_sync_q[0],req_toggle_q};
            if(req_sync_q[1]!=req_seen_q) begin
                src_hold_q<=src_data_i;
                req_seen_q<=req_sync_q[1];
                ack_toggle_q<=req_sync_q[1];
            end
        end
    end
endmodule
