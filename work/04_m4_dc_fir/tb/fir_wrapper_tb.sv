`timescale 1ns/1ps

module fir_wrapper_tb;
    reg clk = 1'b0;
    always #5 clk = ~clk;

    reg rst_n = 1'b0;
    reg clear = 1'b0;
    reg enable = 1'b1;
    reg s_valid = 1'b0;
    wire s_ready;
    reg signed [16:0] s_data = 17'sd0;
    reg [63:0] s_sample_index = 64'd0;
    reg [1:0] s_source_id = 2'd0;
    reg [31:0] s_m3_version = 32'd0;
    reg [31:0] s_m4_version = 32'd7;
    reg s_dc_unsettled = 1'b0;
    reg s_dc_overflow = 1'b0;
    wire fw_valid;
    wire fw_ready;
    wire signed [34:0] fw_data;
    wire [63:0] fw_index;
    wire [1:0] fw_source;
    wire [31:0] fw_m3_version, fw_m4_version;
    wire fw_dc_unsettled, fw_fir_unsettled, fw_dc_overflow;

    reg capacity_hold = 1'b0;
    wire q_s_ready;
    reg q_m_ready = 1'b1;
    wire q_valid;
    wire signed [17:0] q_data;
    wire [63:0] q_index;
    wire [1:0] q_source;
    wire [31:0] q_m3_version, q_m4_version;
    wire q_dc_unsettled, q_fir_unsettled, q_m4_unsettled, q_dc_overflow;
    wire q_sat_pos, q_sat_neg;
    assign fw_ready = capacity_hold ? 1'b0 : q_s_ready;

    fir_wrapper dut (
        .clk(clk), .rst_n(rst_n), .algorithm_state_clear(clear), .enable(enable),
        .s_valid(s_valid), .s_ready(s_ready), .s_data(s_data), .s_sample_index(s_sample_index),
        .s_source_id(s_source_id), .s_m3_config_version(s_m3_version),
        .s_m4_config_version(s_m4_version), .s_dc_unsettled(s_dc_unsettled),
        .s_dc_state_overflow(s_dc_overflow), .m_valid(fw_valid), .m_ready(fw_ready),
        .m_data(fw_data), .m_sample_index(fw_index), .m_source_id(fw_source),
        .m_m3_config_version(fw_m3_version), .m_m4_config_version(fw_m4_version),
        .m_dc_unsettled(fw_dc_unsettled), .m_fir_unsettled(fw_fir_unsettled),
        .m_dc_state_overflow(fw_dc_overflow), .inflight_empty()
    );

    post_scale_quantizer quantizer (
        .clk(clk), .rst_n(rst_n), .clear(clear), .s_valid(fw_valid && !capacity_hold),
        .s_ready(q_s_ready), .s_data(fw_data), .s_sample_index(fw_index),
        .s_source_id(fw_source), .s_m3_config_version(fw_m3_version),
        .s_m4_config_version(fw_m4_version), .s_dc_unsettled(fw_dc_unsettled),
        .s_fir_unsettled(fw_fir_unsettled), .s_dc_state_overflow(fw_dc_overflow),
        .m_valid(q_valid), .m_ready(q_m_ready), .m_data(q_data), .m_sample_index(q_index),
        .m_source_id(q_source), .m_m3_config_version(q_m3_version),
        .m_m4_config_version(q_m4_version), .m_dc_unsettled(q_dc_unsettled),
        .m_fir_unsettled(q_fir_unsettled), .m_m4_unsettled(q_m4_unsettled),
        .m_dc_state_overflow(q_dc_overflow), .m_output_sat_pos(q_sat_pos),
        .m_output_sat_neg(q_sat_neg)
    );

    reg d_valid = 1'b0;
    wire d_ready, d_m_valid;
    reg signed [34:0] d_data = 35'sd0;
    wire signed [17:0] d_m_data;
    wire d_sat_pos, d_sat_neg;
    post_scale_quantizer direct_quantizer (
        .clk(clk), .rst_n(rst_n), .clear(clear), .s_valid(d_valid), .s_ready(d_ready),
        .s_data(d_data), .s_sample_index(64'd0), .s_source_id(2'd0),
        .s_m3_config_version(32'd0), .s_m4_config_version(32'd0),
        .s_dc_unsettled(1'b0), .s_fir_unsettled(1'b0), .s_dc_state_overflow(1'b0),
        .m_valid(d_m_valid), .m_ready(1'b1), .m_data(d_m_data), .m_sample_index(),
        .m_source_id(), .m_m3_config_version(), .m_m4_config_version(),
        .m_dc_unsettled(), .m_fir_unsettled(), .m_m4_unsettled(),
        .m_dc_state_overflow(), .m_output_sat_pos(d_sat_pos), .m_output_sat_neg(d_sat_neg)
    );

    integer input_mem [0:511];
    reg signed [34:0] acc_mem [0:511];
    integer output_mem [0:511];
    integer unsettled_mem [0:511];
    integer sat_pos_mem [0:511];
    integer sat_neg_mem [0:511];
    integer fd, report_fd, parsed, loaded;
    integer phase, expected_count, fw_count, q_count, errors;
    integer cycle_q, first_input_cycle, first_fw_cycle, measured_latency;
    integer capacity_accepted, stall_cycles;
    longint signed scan_input, scan_acc, scan_output, scan_unsettled, scan_sat_pos, scan_sat_neg;
    string vector_path, report_path;
    reg held_q_valid;
    reg signed [17:0] held_q_data;
    reg [130:0] held_q_sideband;

    task compare_integer;
        input longint signed actual;
        input longint signed expected;
        input string label;
        begin
            if (actual !== expected) begin
                $display("FIR_RTL_MISMATCH phase=%0d index=%0d field=%s actual=%0d expected=%0d", phase, fw_count, label, actual, expected);
                errors = errors + 1;
            end
        end
    endtask

    task pulse_reset;
        begin
            @(negedge clk); rst_n = 1'b0; clear = 1'b0; s_valid = 1'b0; q_m_ready = 1'b1;
            repeat (5) @(negedge clk);
            rst_n = 1'b1;
            fw_count = 0; q_count = 0; first_input_cycle = -1; first_fw_cycle = -1;
            held_q_valid = 1'b0;
        end
    endtask

    task drive_sample;
        input integer index;
        input integer add_bubble;
        integer accepted;
        begin
            @(negedge clk);
            s_valid = 1'b1;
            s_data = input_mem[index];
            s_sample_index = index;
            s_source_id = index & 3;
            s_m3_version = 100 + index;
            s_m4_version = 7;
            accepted = 0;
            while (!accepted) begin
                q_m_ready = ((cycle_q % 13) < 9);
                @(posedge clk);
                if (s_valid && s_ready) begin
                    accepted = 1;
                end
                @(negedge clk);
            end
            s_valid = 1'b0;
            if (add_bubble) @(negedge clk);
        end
    endtask

    always @(posedge clk) begin
        cycle_q = cycle_q + 1;
        if (s_valid && s_ready && first_input_cycle < 0)
            first_input_cycle = cycle_q;
        if (fw_valid && first_fw_cycle < 0)
            first_fw_cycle = cycle_q;
        if (fw_valid && fw_ready && phase >= 0) begin
            if (phase == 2) begin
                compare_integer($signed(fw_data), $signed(input_mem[fw_count]) * 131072, "bypass_acc");
                compare_integer(fw_fir_unsettled, 0, "bypass_unsettled");
            end else begin
                compare_integer($signed(fw_data), $signed(acc_mem[fw_count]), "accumulator");
                compare_integer(fw_fir_unsettled, unsettled_mem[fw_count], "fir_unsettled");
            end
            compare_integer(fw_index, fw_count, "fw_sample_index");
            compare_integer(fw_source, fw_count & 3, "fw_source_id");
            compare_integer(fw_m3_version, 100 + fw_count, "fw_m3_version");
            compare_integer(fw_m4_version, 7, "fw_m4_version");
            fw_count = fw_count + 1;
        end
        if (q_valid && !q_m_ready) begin
            stall_cycles = stall_cycles + 1;
            if (held_q_valid && ({q_data,q_index,q_source,q_m3_version,q_m4_version,q_fir_unsettled} !== {held_q_data,held_q_sideband}))
                errors = errors + 1;
            held_q_valid = 1'b1;
            held_q_data = q_data;
            held_q_sideband = {q_index,q_source,q_m3_version,q_m4_version,q_fir_unsettled};
        end else held_q_valid = 1'b0;
        if (q_valid && q_m_ready && phase >= 0) begin
            if (phase == 2)
                compare_integer($signed(q_data), input_mem[q_count], "bypass_quantized");
            else
                compare_integer($signed(q_data), output_mem[q_count], "quantized");
            compare_integer(q_index, q_count, "q_sample_index");
            compare_integer(q_fir_unsettled, (phase == 2) ? 0 : unsettled_mem[q_count], "q_unsettled");
            if (phase != 2) begin
                compare_integer(q_sat_pos, sat_pos_mem[q_count], "sat_pos");
                compare_integer(q_sat_neg, sat_neg_mem[q_count], "sat_neg");
            end
            q_count = q_count + 1;
        end
    end

    initial begin
        if (!$value$plusargs("VECTOR_PATH=%s", vector_path)) vector_path = "fir_rtl_vectors.txt";
        if (!$value$plusargs("REPORT_PATH=%s", report_path)) report_path = "fir_rtl_observed.txt";
        fd = $fopen(vector_path, "r");
        if (fd == 0) $fatal(1, "cannot open FIR vectors %s", vector_path);
        loaded = 0;
        while (!$feof(fd) && loaded < 512) begin
            parsed = $fscanf(fd, "%d %d %d %d %d %d\n", scan_input, scan_acc, scan_output, scan_unsettled, scan_sat_pos, scan_sat_neg);
            if (parsed == 6) begin
                input_mem[loaded] = scan_input;
                acc_mem[loaded] = scan_acc[34:0];
                output_mem[loaded] = scan_output;
                unsettled_mem[loaded] = scan_unsettled;
                sat_pos_mem[loaded] = scan_sat_pos;
                sat_neg_mem[loaded] = scan_sat_neg;
                loaded = loaded + 1;
            end
        end
        $fclose(fd);
        if (loaded != 512) $fatal(1, "expected 512 FIR vectors, got %0d", loaded);
        errors = 0; cycle_q = 0; stall_cycles = 0; phase = -1;

        // Formal IP capacity: isolate wrapper output exactly as A4 did.
        pulse_reset();
        phase = 0; enable = 1'b1; capacity_hold = 1'b1; expected_count = 512;
        capacity_accepted = 0;
        @(negedge clk); s_valid = 1'b0;
        while (!s_ready) @(negedge clk);
        s_valid = 1'b1; s_data = input_mem[0]; s_sample_index = 0; s_source_id = 0; s_m3_version = 100;
        while (s_ready && capacity_accepted < 100) begin
            @(posedge clk);
            if (s_valid && s_ready) capacity_accepted = capacity_accepted + 1;
            @(negedge clk);
            s_data = input_mem[capacity_accepted];
            s_sample_index = capacity_accepted;
            s_source_id = capacity_accepted & 3;
            s_m3_version = 100 + capacity_accepted;
        end
        s_valid = 1'b0;
        expected_count = capacity_accepted;
        if (capacity_accepted != 70) begin
            $display("FORMAL_FIR_CAPACITY_FAIL actual=%0d expected=70", capacity_accepted);
            errors = errors + 1;
        end
        capacity_hold = 1'b0; q_m_ready = 1'b1;
        while (q_count < expected_count) @(negedge clk);

        // Exact formal FIR + quantizer under bubbles and downstream stalls.
        pulse_reset();
        phase = 1; enable = 1'b1; capacity_hold = 1'b0; expected_count = 512;
        for (integer n = 0; n < 512; n = n + 1) begin
            q_m_ready = ((cycle_q % 13) < 9);
            drive_sample(n, (n % 7) == 3);
        end
        @(negedge clk); s_valid = 1'b0; q_m_ready = 1'b1;
        while (q_count < expected_count) @(negedge clk);
        measured_latency = first_fw_cycle - first_input_cycle;
        if (measured_latency != 41) begin
            $display("FORMAL_FIR_LATENCY_FAIL actual=%0d expected=41", measured_latency);
            errors = errors + 1;
        end

        // Bypass compensation has the same 41-cycle latency and preserves values.
        pulse_reset();
        phase = 2; enable = 1'b0; capacity_hold = 1'b0; expected_count = 128;
        for (integer b = 0; b < expected_count; b = b + 1) begin
            q_m_ready = ((cycle_q % 11) < 8);
            drive_sample(b, (b % 9) == 2);
        end
        @(negedge clk); s_valid = 1'b0; q_m_ready = 1'b1;
        while (q_count < expected_count) @(negedge clk);
        if ((first_fw_cycle - first_input_cycle) != 41) begin
            $display("FIR_BYPASS_LATENCY_FAIL actual=%0d expected=41", first_fw_cycle-first_input_cycle);
            errors = errors + 1;
        end

        // Direct quantizer: positive tie, negative tie, and top-code saturation.
        phase = -1;
        @(negedge clk); d_valid = 1'b1; d_data = 35'sd65536;
        @(posedge clk); @(negedge clk); d_valid = 1'b0;
        if (!d_m_valid || $signed(d_m_data) != 1 || d_sat_pos || d_sat_neg) errors = errors + 1;
        @(negedge clk); d_valid = 1'b1; d_data = -35'sd65536;
        @(posedge clk); @(negedge clk); d_valid = 1'b0;
        if (!d_m_valid || $signed(d_m_data) != -1 || d_sat_pos || d_sat_neg) errors = errors + 1;
        @(negedge clk); d_valid = 1'b1; d_data = 35'sd17179869183;
        @(posedge clk); @(negedge clk); d_valid = 1'b0;
        if (!d_m_valid || $signed(d_m_data) != 131071 || !d_sat_pos || d_sat_neg) errors = errors + 1;

        report_fd = $fopen(report_path, "w");
        $fdisplay(report_fd, "FORMAL_FIR_INPUT_WIDTH=17");
        $fdisplay(report_fd, "FORMAL_FIR_OUTPUT_WIDTH=35");
        $fdisplay(report_fd, "FORMAL_FIR_PIPELINE_LATENCY=%0d", measured_latency);
        $fdisplay(report_fd, "FORMAL_FIR_INFLIGHT_CAPACITY=%0d", capacity_accepted);
        $fdisplay(report_fd, "STALL_CYCLES=%0d", stall_cycles);
        $fdisplay(report_fd, "ERRORS=%0d", errors);
        if (errors == 0) begin
            $fdisplay(report_fd, "FIR_DATA_SIDEBAND_ALIGNMENT_PASS=1");
            $fdisplay(report_fd, "FIR_BACKPRESSURE_UNIT_TEST_PASS=1");
            $fdisplay(report_fd, "M4_FIR_RTL_PASS=1");
            $display("M4_FIR_RTL_PASS FIR_BACKPRESSURE_UNIT_TEST_PASS");
        end else begin
            $fdisplay(report_fd, "M4_FIR_RTL_PASS=0");
            $fatal(1, "FIR wrapper regression errors=%0d", errors);
        end
        $fclose(report_fd);
        $finish;
    end

    initial begin
        #2000000;
        $fatal(1, "FIR wrapper testbench watchdog timeout");
    end
endmodule
