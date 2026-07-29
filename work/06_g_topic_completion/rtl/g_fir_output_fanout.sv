`timescale 1ns/1ps

module g_fir_output_fanout #(
    parameter integer WARMUP_OUTPUTS = 16,
    parameter integer FRAME_SAMPLES  = 8192,
    parameter integer COEFF_FRAC     = 17
) (
    input  wire         aclk,
    input  wire         aresetn,
    input  wire [39:0]  s_axis_tdata,
    input  wire         s_axis_tvalid,
    output wire         s_axis_tready,
    input  wire         s_axis_tlast,

    output wire [31:0]  m_axis_sample_tdata,
    output wire         m_axis_sample_tvalid,
    input  wire         m_axis_sample_tready,
    output wire         m_axis_sample_tlast,

    output wire [47:0]  m_axis_fft_tdata,
    output wire         m_axis_fft_tvalid,
    input  wire         m_axis_fft_tready,
    output wire         m_axis_fft_tlast,
    output wire         frame_error_o
);
    localparam integer TOTAL_OUTPUTS = WARMUP_OUTPUTS + FRAME_SAMPLES;
    localparam integer COUNT_W = $clog2(TOTAL_OUTPUTS + 1);
    reg [COUNT_W-1:0] output_count;
    reg frame_error_q;
    wire signed [40:0] rounded_pre = $signed({s_axis_tdata[39], s_axis_tdata}) + (41'sd1 <<< (COEFF_FRAC-1));
    wire signed [40:0] rounded = rounded_pre >>> COEFF_FRAC;
    reg signed [23:0] sample_now;
    reg signed [23:0] sample_q;
    reg sample_pending, fft_pending, last_q;
    wire emit = (output_count >= WARMUP_OUTPUTS) && (output_count < TOTAL_OUTPUTS);

    always @* begin
        // FIR full precision is input_integer * Q1.17 coefficient.  Add half
        // an LSB before the arithmetic shift and saturate to signed 24 bits.
        if (rounded > 41'sd8388607)
            sample_now = 24'sh7fffff;
        else if (rounded < -41'sd8388608)
            sample_now = -24'sd8388608;
        else
            sample_now = rounded[23:0];
    end

    // One shared holding register tracks consumption independently on both
    // branches.  A simple AND of READY signals is insufficient because the
    // ready branch would otherwise accept the same VALID beat repeatedly.
    assign s_axis_tready = aresetn && !sample_pending && !fft_pending;
    assign m_axis_sample_tdata  = {{8{sample_q[23]}}, sample_q};
    assign m_axis_sample_tvalid = aresetn && sample_pending;
    assign m_axis_sample_tlast  = last_q;
    // XFFT complex input packing: real in bits 23:0, imaginary in 47:24.
    assign m_axis_fft_tdata  = {24'd0, sample_q};
    assign m_axis_fft_tvalid = aresetn && fft_pending;
    assign m_axis_fft_tlast  = last_q;
    assign frame_error_o = frame_error_q;

    always @(posedge aclk) begin
        if (!aresetn) begin
            output_count <= {COUNT_W{1'b0}};
            frame_error_q <= 1'b0;
            sample_q <= 24'sd0;
            last_q <= 1'b0;
            sample_pending <= 1'b0;
            fft_pending <= 1'b0;
        end else begin
            if (sample_pending && m_axis_sample_tready)
                sample_pending <= 1'b0;
            if (fft_pending && m_axis_fft_tready)
                fft_pending <= 1'b0;
            if (s_axis_tvalid && s_axis_tready) begin
                if (emit) begin
                    sample_q <= sample_now;
                    last_q <= (output_count == TOTAL_OUTPUTS-1);
                    sample_pending <= 1'b1;
                    fft_pending <= 1'b1;
                end
                if (s_axis_tlast) begin
                    if (output_count != TOTAL_OUTPUTS-1)
                        frame_error_q <= 1'b1;
                    output_count <= {COUNT_W{1'b0}};
                end else if (output_count == TOTAL_OUTPUTS-1) begin
                    frame_error_q <= 1'b1;
                    output_count <= {COUNT_W{1'b0}};
                end else begin
                    output_count <= output_count + 1'b1;
                end
            end
        end
    end
endmodule
