`timescale 1ns/1ps

module cdc_toggle_sync (
    input  logic src_clk,
    input  logic src_rst,
    input  logic src_pulse_i,
    output logic src_toggle_o,
    input  logic dest_clk,
    input  logic dest_rst,
    output logic dest_pulse_o
);
    (* ASYNC_REG="TRUE" *) logic [1:0] dest_sync_q;
    logic dest_seen_q;
    logic [1:0] dest_rearm_q;
    logic dest_armed_q;

    always_ff @(posedge src_clk) begin
        if(src_rst) src_toggle_o<=1'b0;
        else if(src_pulse_i) src_toggle_o<=~src_toggle_o;
    end

    always_ff @(posedge dest_clk) begin
        if(dest_rst) begin
            dest_sync_q<=0;dest_seen_q<=0;dest_rearm_q<=0;dest_armed_q<=0;dest_pulse_o<=0;
        end
        else begin
            dest_sync_q<={dest_sync_q[0],src_toggle_o};
            dest_rearm_q<={dest_rearm_q[0],1'b1};
            dest_pulse_o<=0;
            // A destination-only reset must not reinterpret an already-high
            // source toggle as a new command.  Re-synchronize and adopt the
            // current level before accepting subsequent edges.
            if(!dest_armed_q) begin
                dest_seen_q<=dest_sync_q[1];
                if(&dest_rearm_q)dest_armed_q<=1;
            end else begin
                dest_pulse_o<=dest_sync_q[1]^dest_seen_q;
                if(dest_sync_q[1]^dest_seen_q)dest_seen_q<=dest_sync_q[1];
            end
        end
    end
endmodule
