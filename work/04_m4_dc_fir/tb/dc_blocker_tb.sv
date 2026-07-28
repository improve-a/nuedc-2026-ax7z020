`timescale 1ns/1ps

module dc_blocker_tb;
    reg clk = 1'b0;
    always #5 clk = ~clk;

    reg rst_n, algorithm_state_clear, status_clear, enable;
    reg s_valid, m_ready;
    reg signed [15:0] s_data;
    reg [63:0] s_sample_index;
    reg [1:0] s_source_id;
    reg [31:0] s_m3_config_version, s_m4_config_version;
    wire s_ready, m_valid;
    wire signed [16:0] m_data;
    wire [63:0] m_sample_index;
    wire [1:0] m_source_id;
    wire [31:0] m_m3_config_version, m_m4_config_version;
    wire m_dc_unsettled, m_state_overflow, m_output_sat_pos, m_output_sat_neg;

    dc_blocker #(.DC_WARMUP_SAMPLES(8)) dut (
        .clk(clk), .rst_n(rst_n), .algorithm_state_clear(algorithm_state_clear),
        .status_clear(status_clear), .enable(enable), .s_valid(s_valid), .s_ready(s_ready),
        .s_data(s_data), .s_sample_index(s_sample_index), .s_source_id(s_source_id),
        .s_m3_config_version(s_m3_config_version), .s_m4_config_version(s_m4_config_version),
        .m_valid(m_valid), .m_ready(m_ready), .m_data(m_data), .m_sample_index(m_sample_index),
        .m_source_id(m_source_id), .m_m3_config_version(m_m3_config_version),
        .m_m4_config_version(m_m4_config_version), .m_dc_unsettled(m_dc_unsettled),
        .m_state_overflow(m_state_overflow), .m_output_sat_pos(m_output_sat_pos),
        .m_output_sat_neg(m_output_sat_neg)
    );

    integer fd, report_fd, parsed, cycle_count, error_count, stall_count;
    integer i_rst_n, i_clear, i_status_clear, i_enable, i_s_valid, i_m_ready;
    integer i_data, i_sample_index, i_source_id, i_m3_version, i_m4_version;
    integer e_s_ready, e_m_valid, e_data, e_sample_index, e_source_id;
    integer e_m3_version, e_m4_version, e_unsettled, e_state_overflow, e_sat_pos, e_sat_neg;
    string vector_path, report_path;
    reg [16:0] held_data;
    reg [63:0] held_index;
    reg [67:0] held_sideband;
    reg held_valid;

    task check_equal;
        input integer actual;
        input integer expected;
        input string label;
        begin
            if (actual !== expected) begin
                $display("DC_RTL_MISMATCH cycle=%0d field=%s actual=%0d expected=%0d", cycle_count, label, actual, expected);
                error_count = error_count + 1;
            end
        end
    endtask

    initial begin
        if (!$value$plusargs("VECTOR_PATH=%s", vector_path)) vector_path = "dc_rtl_vectors.txt";
        if (!$value$plusargs("REPORT_PATH=%s", report_path)) report_path = "dc_rtl_observed.txt";
        fd = $fopen(vector_path, "r");
        if (fd == 0) $fatal(1, "cannot open vector file %s", vector_path);
        cycle_count = 0;
        error_count = 0;
        stall_count = 0;
        held_valid = 1'b0;
        rst_n = 0; algorithm_state_clear = 0; status_clear = 0; enable = 0;
        s_valid = 0; m_ready = 0; s_data = 0; s_sample_index = 0; s_source_id = 0;
        s_m3_config_version = 0; s_m4_config_version = 0;

        while (!$feof(fd)) begin
            parsed = $fscanf(fd, "%d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d %d\n",
                i_rst_n, i_clear, i_status_clear, i_enable, i_s_valid, i_m_ready,
                i_data, i_sample_index, i_source_id, i_m3_version, i_m4_version,
                e_s_ready, e_m_valid, e_data, e_sample_index, e_source_id,
                e_m3_version, e_m4_version, e_unsettled, e_state_overflow, e_sat_pos, e_sat_neg);
            if (parsed == 22) begin
                @(negedge clk);
                rst_n = i_rst_n; algorithm_state_clear = i_clear; status_clear = i_status_clear;
                enable = i_enable; s_valid = i_s_valid; m_ready = i_m_ready; s_data = i_data;
                s_sample_index = i_sample_index; s_source_id = i_source_id;
                s_m3_config_version = i_m3_version; s_m4_config_version = i_m4_version;
                @(posedge clk); #1;
                check_equal(s_ready, e_s_ready, "s_ready");
                check_equal(m_valid, e_m_valid, "m_valid");
                if (e_m_valid) begin
                    check_equal($signed(m_data), e_data, "m_data");
                    check_equal(m_sample_index, e_sample_index, "sample_index");
                    check_equal(m_source_id, e_source_id, "source_id");
                    check_equal(m_m3_config_version, e_m3_version, "m3_version");
                    check_equal(m_m4_config_version, e_m4_version, "m4_version");
                    check_equal(m_dc_unsettled, e_unsettled, "unsettled");
                    check_equal(m_state_overflow, e_state_overflow, "state_overflow");
                    check_equal(m_output_sat_pos, e_sat_pos, "sat_pos");
                    check_equal(m_output_sat_neg, e_sat_neg, "sat_neg");
                end
                if (m_valid && !m_ready) begin
                    stall_count = stall_count + 1;
                    if (held_valid) begin
                        if (m_data !== held_data || m_sample_index !== held_index ||
                            {m_source_id,m_m3_config_version,m_m4_config_version,m_dc_unsettled,m_state_overflow} !== held_sideband)
                            error_count = error_count + 1;
                    end
                    held_valid = 1'b1;
                    held_data = m_data;
                    held_index = m_sample_index;
                    held_sideband = {m_source_id,m_m3_config_version,m_m4_config_version,m_dc_unsettled,m_state_overflow};
                end else held_valid = 1'b0;
                cycle_count = cycle_count + 1;
            end
        end
        $fclose(fd);
        report_fd = $fopen(report_path, "w");
        $fdisplay(report_fd, "CYCLES=%0d", cycle_count);
        $fdisplay(report_fd, "STALL_CYCLES=%0d", stall_count);
        $fdisplay(report_fd, "ERRORS=%0d", error_count);
        if (error_count == 0) begin
            $fdisplay(report_fd, "DC_PYTHON_INTEGER_EXACT_MATCH=1");
            $fdisplay(report_fd, "DC_STALL_STABILITY_PASS=1");
            $fdisplay(report_fd, "M4_DC_RTL_PASS=1");
            $display("M4_DC_RTL_PASS cycles=%0d stalls=%0d", cycle_count, stall_count);
        end else begin
            $fdisplay(report_fd, "M4_DC_RTL_PASS=0");
            $fatal(1, "DC RTL regression failed errors=%0d", error_count);
        end
        $fclose(report_fd);
        $finish;
    end
endmodule
