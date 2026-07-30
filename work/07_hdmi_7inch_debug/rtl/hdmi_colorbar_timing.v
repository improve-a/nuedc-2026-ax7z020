`timescale 1ns/1ps

module hdmi_colorbar_timing #(
    parameter integer H_ACTIVE = 1280,
    parameter integer H_FRONT  = 110,
    parameter integer H_SYNC   = 40,
    parameter integer H_BACK   = 220,
    parameter integer V_ACTIVE = 720,
    parameter integer V_FRONT  = 5,
    parameter integer V_SYNC   = 5,
    parameter integer V_BACK   = 20,
    parameter integer HSYNC_POSITIVE = 1,
    parameter integer VSYNC_POSITIVE = 1
) (
    input  wire        pixel_clk_i,
    input  wire        resetn_i,
    output reg  [23:0] rgb_o,
    output wire        de_o,
    output wire        hsync_o,
    output wire        vsync_o,
    output reg         frame_toggle_o
);
    localparam integer H_TOTAL = H_ACTIVE + H_FRONT + H_SYNC + H_BACK;
    localparam integer V_TOTAL = V_ACTIVE + V_FRONT + V_SYNC + V_BACK;

    reg [11:0] h_count;
    reg [11:0] v_count;
    wire hsync_active;
    wire vsync_active;
    wire active_video;

    assign active_video = (h_count < H_ACTIVE) && (v_count < V_ACTIVE);
    assign de_o = resetn_i && active_video;
    assign hsync_active = (h_count >= (H_ACTIVE + H_FRONT)) &&
                          (h_count <  (H_ACTIVE + H_FRONT + H_SYNC));
    assign vsync_active = (v_count >= (V_ACTIVE + V_FRONT)) &&
                          (v_count <  (V_ACTIVE + V_FRONT + V_SYNC));
    assign hsync_o = resetn_i && (HSYNC_POSITIVE ? hsync_active : ~hsync_active);
    assign vsync_o = resetn_i && (VSYNC_POSITIVE ? vsync_active : ~vsync_active);

    always @(posedge pixel_clk_i or negedge resetn_i) begin
        if (!resetn_i) begin
            h_count <= 0;
            v_count <= 0;
            frame_toggle_o <= 1'b0;
        end else if (h_count == H_TOTAL - 1) begin
            h_count <= 0;
            if (v_count == V_TOTAL - 1) begin
                v_count <= 0;
                frame_toggle_o <= ~frame_toggle_o;
            end else begin
                v_count <= v_count + 1'b1;
            end
        end else begin
            h_count <= h_count + 1'b1;
        end
    end

    // Eight full-height bars plus a white border and center cross. The pattern
    // makes cropping, polarity errors, and unstable frame timing easy to see.
    always @* begin
        if (!active_video) begin
            rgb_o = 24'h000000;
        end else if ((h_count < 4) || (h_count >= H_ACTIVE - 4) ||
                     (v_count < 4) || (v_count >= V_ACTIVE - 4) ||
                     (h_count == H_ACTIVE / 2) || (v_count == V_ACTIVE / 2)) begin
            rgb_o = 24'hFFFFFF;
        end else if (h_count < (H_ACTIVE * 1) / 8) begin
            rgb_o = 24'hFFFFFF;
        end else if (h_count < (H_ACTIVE * 2) / 8) begin
            rgb_o = 24'hFFFF00;
        end else if (h_count < (H_ACTIVE * 3) / 8) begin
            rgb_o = 24'h00FFFF;
        end else if (h_count < (H_ACTIVE * 4) / 8) begin
            rgb_o = 24'h00FF00;
        end else if (h_count < (H_ACTIVE * 5) / 8) begin
            rgb_o = 24'hFF00FF;
        end else if (h_count < (H_ACTIVE * 6) / 8) begin
            rgb_o = 24'hFF0000;
        end else if (h_count < (H_ACTIVE * 7) / 8) begin
            rgb_o = 24'h0000FF;
        end else begin
            rgb_o = 24'h000000;
        end
    end
endmodule
