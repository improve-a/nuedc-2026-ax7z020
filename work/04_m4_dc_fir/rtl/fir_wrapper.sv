`timescale 1ns/1ps

module fir_wrapper #(
    parameter integer SIDEBAND_FIFO_DEPTH = 128,
    parameter integer BYPASS_DELAY = 41
) (
    input  wire clk,
    input  wire rst_n,
    input  wire algorithm_state_clear,
    input  wire enable,
    input  wire s_valid,
    output wire s_ready,
    input  wire signed [16:0] s_data,
    input  wire [63:0] s_sample_index,
    input  wire [1:0] s_source_id,
    input  wire [31:0] s_m3_config_version,
    input  wire [31:0] s_m4_config_version,
    input  wire s_dc_unsettled,
    input  wire s_dc_state_overflow,
    output wire m_valid,
    input  wire m_ready,
    output wire signed [34:0] m_data,
    output wire [63:0] m_sample_index,
    output wire [1:0] m_source_id,
    output wire [31:0] m_m3_config_version,
    output wire [31:0] m_m4_config_version,
    output wire m_dc_unsettled,
    output wire m_fir_unsettled,
    output wire m_dc_state_overflow,
    output wire inflight_empty
);
    localparam integer PTR_W = $clog2(SIDEBAND_FIFO_DEPTH);
    localparam integer COUNT_W = $clog2(SIDEBAND_FIFO_DEPTH + 1);

    wire ip_aresetn = rst_n && !algorithm_state_clear;
    wire ip_s_ready;
    wire ip_m_valid;
    wire ip_m_ready;
    wire signed [39:0] ip_m_data;
    wire signed [23:0] ip_s_data = {{7{s_data[16]}}, s_data};
    wire fifo_full;
    wire fifo_empty;
    wire fir_s_valid = s_valid && enable && !fifo_full;
    wire fir_s_ready = ip_s_ready && !fifo_full;
    wire fir_in_fire = fir_s_valid && ip_s_ready;
    wire fir_out_valid = ip_m_valid && !fifo_empty;
    wire fir_out_fire = fir_out_valid && m_ready && enable;
    assign ip_m_ready = m_ready && !fifo_empty && enable;

    reg [PTR_W-1:0] write_ptr_q, read_ptr_q;
    reg [COUNT_W-1:0] count_q;
    reg [5:0] warmup_q;
    reg [63:0] sample_index_mem [0:SIDEBAND_FIFO_DEPTH-1];
    reg [1:0] source_id_mem [0:SIDEBAND_FIFO_DEPTH-1];
    reg [31:0] m3_version_mem [0:SIDEBAND_FIFO_DEPTH-1];
    reg [31:0] m4_version_mem [0:SIDEBAND_FIFO_DEPTH-1];
    reg dc_unsettled_mem [0:SIDEBAND_FIFO_DEPTH-1];
    reg fir_unsettled_mem [0:SIDEBAND_FIFO_DEPTH-1];
    reg dc_state_overflow_mem [0:SIDEBAND_FIFO_DEPTH-1];

    assign fifo_full = (count_q == SIDEBAND_FIFO_DEPTH);
    assign fifo_empty = (count_q == 0);

    m4_fir_core fir_ip (
        .aresetn(ip_aresetn),
        .aclk(clk),
        .s_axis_data_tvalid(fir_s_valid),
        .s_axis_data_tready(ip_s_ready),
        .s_axis_data_tdata(ip_s_data),
        .m_axis_data_tvalid(ip_m_valid),
        .m_axis_data_tready(ip_m_ready),
        .m_axis_data_tdata(ip_m_data)
    );

    always @(posedge clk) begin
        if (!rst_n || algorithm_state_clear) begin
            write_ptr_q <= {PTR_W{1'b0}};
            read_ptr_q <= {PTR_W{1'b0}};
            count_q <= {COUNT_W{1'b0}};
            warmup_q <= 6'd0;
        end else begin
            if (fir_in_fire) begin
                sample_index_mem[write_ptr_q] <= s_sample_index;
                source_id_mem[write_ptr_q] <= s_source_id;
                m3_version_mem[write_ptr_q] <= s_m3_config_version;
                m4_version_mem[write_ptr_q] <= s_m4_config_version;
                dc_unsettled_mem[write_ptr_q] <= s_dc_unsettled;
                fir_unsettled_mem[write_ptr_q] <= (warmup_q < 6'd62);
                dc_state_overflow_mem[write_ptr_q] <= s_dc_state_overflow;
                write_ptr_q <= write_ptr_q + {{(PTR_W-1){1'b0}}, 1'b1};
                if (warmup_q < 6'd62)
                    warmup_q <= warmup_q + 6'd1;
            end
            if (fir_out_fire)
                read_ptr_q <= read_ptr_q + {{(PTR_W-1){1'b0}}, 1'b1};
            case ({fir_in_fire, fir_out_fire})
                2'b10: count_q <= count_q + {{(COUNT_W-1){1'b0}}, 1'b1};
                2'b01: count_q <= count_q - {{(COUNT_W-1){1'b0}}, 1'b1};
                default: count_q <= count_q;
            endcase
        end
    end

    wire bypass_s_ready;
    wire bypass_m_valid;
    wire signed [34:0] bypass_m_data;
    wire [63:0] bypass_m_sample_index;
    wire [1:0] bypass_m_source_id;
    wire [31:0] bypass_m3_version, bypass_m4_version;
    wire bypass_dc_unsettled, bypass_dc_state_overflow, bypass_empty;
    wire signed [34:0] bypass_s_data = $signed({{18{s_data[16]}}, s_data}) <<< 17;

    fir_bypass_delay #(.DEPTH(BYPASS_DELAY)) bypass_delay (
        .clk(clk), .rst_n(rst_n), .clear(algorithm_state_clear),
        .s_valid(s_valid && !enable), .s_ready(bypass_s_ready), .s_data(bypass_s_data),
        .s_sample_index(s_sample_index), .s_source_id(s_source_id),
        .s_m3_config_version(s_m3_config_version), .s_m4_config_version(s_m4_config_version),
        .s_dc_unsettled(s_dc_unsettled), .s_dc_state_overflow(s_dc_state_overflow),
        .m_valid(bypass_m_valid), .m_ready(m_ready && !enable), .m_data(bypass_m_data),
        .m_sample_index(bypass_m_sample_index), .m_source_id(bypass_m_source_id),
        .m_m3_config_version(bypass_m3_version), .m_m4_config_version(bypass_m4_version),
        .m_dc_unsettled(bypass_dc_unsettled), .m_dc_state_overflow(bypass_dc_state_overflow),
        .empty(bypass_empty)
    );

    assign s_ready = enable ? fir_s_ready : bypass_s_ready;
    assign m_valid = enable ? fir_out_valid : bypass_m_valid;
    assign m_data = enable ? ip_m_data[34:0] : bypass_m_data;
    assign m_sample_index = enable ? sample_index_mem[read_ptr_q] : bypass_m_sample_index;
    assign m_source_id = enable ? source_id_mem[read_ptr_q] : bypass_m_source_id;
    assign m_m3_config_version = enable ? m3_version_mem[read_ptr_q] : bypass_m3_version;
    assign m_m4_config_version = enable ? m4_version_mem[read_ptr_q] : bypass_m4_version;
    assign m_dc_unsettled = enable ? dc_unsettled_mem[read_ptr_q] : bypass_dc_unsettled;
    assign m_fir_unsettled = enable ? fir_unsettled_mem[read_ptr_q] : 1'b0;
    assign m_dc_state_overflow = enable ? dc_state_overflow_mem[read_ptr_q] : bypass_dc_state_overflow;
    assign inflight_empty = enable ? (fifo_empty && !ip_m_valid) : bypass_empty;
endmodule
