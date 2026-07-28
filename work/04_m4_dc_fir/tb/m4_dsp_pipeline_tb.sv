`timescale 1ns/1ps

module m4_dsp_pipeline_tb;
    reg clk = 1'b0;
    always #5 clk = ~clk;

    reg rst_n = 1'b0;
    reg clear = 1'b0;
    reg status_clear = 1'b0;
    reg [1:0] mode = 2'd0;
    reg input_stream_stopped = 1'b1;
    reg file_valid = 1'b0;
    wire pipe_ready;
    reg signed [15:0] file_data = 16'sd0;
    reg [63:0] file_index = 64'd0;
    reg [1:0] file_source = 2'd0;
    reg [31:0] file_m3 = 32'd0;
    reg [31:0] file_m4 = 32'd0;
    reg use_m1 = 1'b0;

    reg m1_start = 1'b0;
    wire [31:0] m1_data;
    wire m1_valid, m1_ready, m1_last, m1_running;
    reg [63:0] m1_index_q = 64'd0;
    m1_axis_stream_source #(.DATA_W(32), .PRBS_W(31)) m1_source (
        .clk(clk), .rst(!rst_n), .start_i(m1_start), .mode_i(3'd0),
        .fixed_value_i(32'd0), .counter_init_i(32'hFFFFF800), .prbs_seed_i(31'h1),
        .m_axis_tdata(m1_data), .m_axis_tvalid(m1_valid), .m_axis_tready(m1_ready),
        .m_axis_tlast(m1_last), .running_o(m1_running)
    );

    wire pipe_s_valid = use_m1 ? m1_valid : file_valid;
    wire signed [15:0] pipe_s_data = use_m1 ? $signed(m1_data[15:0]) : file_data;
    wire [63:0] pipe_s_index = use_m1 ? m1_index_q : file_index;
    wire [1:0] pipe_s_source = use_m1 ? 2'd1 : file_source;
    wire [31:0] pipe_s_m3 = use_m1 ? 32'd55 : file_m3;
    wire [31:0] pipe_s_m4 = use_m1 ? 32'd9 : file_m4;
    assign m1_ready = use_m1 && pipe_ready;

    reg m_ready = 1'b1;
    wire m_valid;
    wire signed [17:0] m_data;
    wire [63:0] m_index;
    wire [1:0] m_source;
    wire [31:0] m_m3, m_m4;
    wire dc_unsettled, fir_unsettled, m4_unsettled, dc_overflow, sat_pos, sat_neg, m4_idle;
    reg debug_ready = 1'b0;
    wire debug_valid;
    wire signed [17:0] debug_data;
    wire [63:0] debug_index;
    wire debug_drop;

    m4_dsp_pipeline #(.DC_WARMUP_SAMPLES(16)) dut (
        .clk(clk), .rst_n(rst_n), .algorithm_state_clear(clear), .status_clear(status_clear),
        .mode(mode), .input_stream_stopped(input_stream_stopped), .s_valid(pipe_s_valid),
        .s_ready(pipe_ready), .s_data(pipe_s_data), .s_sample_index(pipe_s_index),
        .s_source_id(pipe_s_source), .s_m3_config_version(pipe_s_m3),
        .s_m4_config_version(pipe_s_m4), .m_valid(m_valid), .m_ready(m_ready),
        .m_data(m_data), .m_sample_index(m_index), .m_source_id(m_source),
        .m_m3_config_version(m_m3), .m_m4_config_version(m_m4),
        .m_dc_unsettled(dc_unsettled), .m_fir_unsettled(fir_unsettled),
        .m_m4_unsettled(m4_unsettled), .m_dc_state_overflow(dc_overflow),
        .m_output_sat_pos(sat_pos), .m_output_sat_neg(sat_neg), .m4_idle(m4_idle),
        .debug_valid(debug_valid), .debug_ready(debug_ready), .debug_data(debug_data),
        .debug_sample_index(debug_index), .debug_drop_event(debug_drop)
    );

    integer vector_mode [0:1023];
    integer input_mem [0:1023];
    integer output_mem [0:1023];
    integer dc_u_mem [0:1023];
    integer fir_u_mem [0:1023];
    integer sat_p_mem [0:1023];
    integer sat_n_mem [0:1023];
    integer neg_data_mem [0:255];
    integer neg_index_mem [0:255];
    integer fd, report_fd, parsed, loaded;
    integer phase, input_count, output_count, expected_count, errors, cycle_q;
    integer first_input_cycle, first_output_cycle, measured_latency [0:3];
    integer debug_drop_count, debug_receive_count, last_debug_index;
    integer stall_cycles, saturation_commit_count, nonpausable_drop_count, neg_accepted;
    integer stall_stability_errors, debug_alignment_errors, debug_order_errors, phase_count_errors;
    integer last_main_fire;
    reg held_valid;
    reg signed [17:0] held_data;
    reg [134:0] held_bundle;
    string vector_path, report_path;

    task compare_value;
        input longint signed actual;
        input longint signed expected;
        input string label;
        begin
            if (actual !== expected) begin
                $display("PIPELINE_MISMATCH phase=%0d out=%0d field=%s actual=%0d expected=%0d", phase, output_count, label, actual, expected);
                errors = errors + 1;
            end
        end
    endtask

    task reset_pipeline;
        begin
            @(negedge clk); rst_n = 1'b0; clear = 1'b0; file_valid = 1'b0; use_m1 = 1'b0;
            input_stream_stopped = 1'b1; m_ready = 1'b1; debug_ready = 1'b0;
            repeat (5) @(negedge clk);
            rst_n = 1'b1;
            repeat (5) @(negedge clk);
        end
    endtask

    task clear_pipeline;
        begin
            input_stream_stopped = 1'b1;
            while (!m4_idle) @(negedge clk);
            @(negedge clk); clear = 1'b1;
            @(negedge clk); clear = 1'b0;
            repeat (5) @(negedge clk);
        end
    endtask

    task initialize_phase;
        input integer new_phase;
        begin
            phase = new_phase;
            input_count = 0; output_count = 0; expected_count = 0;
            first_input_cycle = -1; first_output_cycle = -1;
            held_valid = 1'b0; last_debug_index = -1;
            mode = new_phase[1:0];
        end
    endtask

    task drive_file_sample;
        input integer local_index;
        integer accepted;
        integer absolute_index;
        begin
            absolute_index = phase * 256 + local_index;
            @(negedge clk);
            file_valid = 1'b1;
            file_data = input_mem[absolute_index];
            file_index = local_index;
            file_source = phase[1:0];
            file_m3 = 32'h40 + phase;
            file_m4 = 32'h100 + phase;
            accepted = 0;
            while (!accepted) begin
                if (output_count == 0) m_ready = 1'b1;
                else m_ready = ((cycle_q % 17) < 12);
                debug_ready = ((cycle_q % 19) < 4);
                @(posedge clk);
                if (file_valid && pipe_ready) accepted = 1;
                @(negedge clk);
            end
            file_valid = 1'b0;
            if ((local_index % 11) == 4) @(negedge clk);
        end
    endtask

    always @(posedge clk) begin
        cycle_q = cycle_q + 1;
        if (!rst_n || clear) begin
            m1_index_q <= 64'd0;
        end else if (m1_valid && m1_ready) begin
            m1_index_q <= m1_index_q + 64'd1;
        end

        if (pipe_s_valid && pipe_ready) begin
            if (first_input_cycle < 0) first_input_cycle = cycle_q;
            input_count = input_count + 1;
            if (phase == 5) begin
                neg_data_mem[neg_accepted] = $signed(pipe_s_data);
                neg_index_mem[neg_accepted] = pipe_s_index;
                neg_accepted = neg_accepted + 1;
            end
        end else if (pipe_s_valid && !pipe_ready && phase == 5) begin
            nonpausable_drop_count = nonpausable_drop_count + 1;
        end

        if (m_valid && first_output_cycle < 0)
            first_output_cycle = cycle_q;
        if (m_valid && !m_ready) begin
            stall_cycles = stall_cycles + 1;
            if (held_valid && ({m_data,m_index,m_source,m_m3,m_m4,dc_unsettled,fir_unsettled,m4_unsettled,sat_pos,sat_neg} !== {held_data,held_bundle}))
            begin
                errors = errors + 1;
                stall_stability_errors = stall_stability_errors + 1;
            end
            held_valid = 1'b1;
            held_data = m_data;
            held_bundle = {m_index,m_source,m_m3,m_m4,dc_unsettled,fir_unsettled,m4_unsettled,sat_pos,sat_neg};
        end else held_valid = 1'b0;

        if (m_valid && m_ready && phase >= 0) begin
            if (phase < 4) begin
                compare_value($signed(m_data), output_mem[phase*256+output_count], "data");
                compare_value(m_index, output_count, "sample_index");
                compare_value(m_source, phase, "source_id");
                compare_value(m_m3, 32'h40 + phase, "m3_version");
                compare_value(m_m4, 32'h100 + phase, "m4_version");
                compare_value(dc_unsettled, dc_u_mem[phase*256+output_count], "dc_unsettled");
                compare_value(fir_unsettled, fir_u_mem[phase*256+output_count], "fir_unsettled");
                compare_value(m4_unsettled, dc_u_mem[phase*256+output_count] || fir_u_mem[phase*256+output_count], "m4_unsettled");
                compare_value(sat_pos, sat_p_mem[phase*256+output_count], "sat_pos");
                compare_value(sat_neg, sat_n_mem[phase*256+output_count], "sat_neg");
            end else if (phase == 4) begin
                compare_value($signed(m_data), -2048 + output_count, "m1_raw_data");
                compare_value(m_index, output_count, "m1_sample_index");
                compare_value(m_source, 1, "m1_source_id");
                compare_value(m_m3, 55, "m1_m3_version");
                compare_value(m_m4, 9, "m1_m4_version");
            end else if (phase == 5) begin
                compare_value($signed(m_data), neg_data_mem[output_count], "unpausable_accepted_data");
                compare_value(m_index, neg_index_mem[output_count], "unpausable_accepted_index");
            end
            if (sat_pos || sat_neg) saturation_commit_count = saturation_commit_count + 1;
            output_count = output_count + 1;
        end

        if (debug_drop) begin
            debug_drop_count = debug_drop_count + 1;
            if (!last_main_fire) begin
                errors = errors + 1;
                debug_alignment_errors = debug_alignment_errors + 1;
            end
        end
        if (debug_valid && debug_ready) begin
            if (last_debug_index >= 0 && debug_index <= last_debug_index) begin
                errors = errors + 1;
                debug_order_errors = debug_order_errors + 1;
            end
            last_debug_index = debug_index;
            debug_receive_count = debug_receive_count + 1;
        end
        last_main_fire = m_valid && m_ready;
    end

    initial begin
        if (!$value$plusargs("VECTOR_PATH=%s", vector_path)) vector_path = "pipeline_vectors.txt";
        if (!$value$plusargs("REPORT_PATH=%s", report_path)) report_path = "pipeline_observed.txt";
        fd = $fopen(vector_path, "r");
        if (fd == 0) $fatal(1, "cannot open pipeline vectors %s", vector_path);
        loaded = 0;
        while (!$feof(fd) && loaded < 1024) begin
            parsed = $fscanf(fd, "%d %d %d %d %d %d %d\n", vector_mode[loaded], input_mem[loaded],
                output_mem[loaded], dc_u_mem[loaded], fir_u_mem[loaded], sat_p_mem[loaded], sat_n_mem[loaded]);
            if (parsed == 7) loaded = loaded + 1;
        end
        $fclose(fd);
        if (loaded != 1024) $fatal(1, "expected 1024 pipeline vectors, got %0d", loaded);
        errors = 0; cycle_q = 0; debug_drop_count = 0; debug_receive_count = 0;
        stall_cycles = 0; saturation_commit_count = 0; nonpausable_drop_count = 0;
        stall_stability_errors = 0; debug_alignment_errors = 0; debug_order_errors = 0; phase_count_errors = 0;
        neg_accepted = 0; last_main_fire = 0; phase = -1;
        reset_pipeline();

        for (integer p = 0; p < 4; p = p + 1) begin
            if (p != 0) clear_pipeline();
            initialize_phase(p);
            input_stream_stopped = 1'b0;
            for (integer n = 0; n < 256; n = n + 1)
                drive_file_sample(n);
            @(negedge clk); file_valid = 1'b0; input_stream_stopped = 1'b1; m_ready = 1'b1; debug_ready = 1'b1;
            expected_count = 256;
            while (output_count < expected_count) @(negedge clk);
            while (!m4_idle) @(negedge clk);
            measured_latency[p] = first_output_cycle - first_input_cycle;
            if (measured_latency[p] != 44) begin errors = errors + 1; phase_count_errors = phase_count_errors + 1; end
            if (input_count != 256 || output_count != 256) begin errors = errors + 1; phase_count_errors = phase_count_errors + 1; end
        end

        // Existing M1 counter source drives the canonical RAW path.
        clear_pipeline();
        initialize_phase(4); mode = 2'd0; use_m1 = 1'b1; input_stream_stopped = 1'b0;
        @(negedge clk); m1_start = 1'b1;
        @(negedge clk); m1_start = 1'b0;
        while (input_count < 64) begin
            m_ready = 1'b1; debug_ready = ((cycle_q % 7) == 0); @(negedge clk);
        end
        use_m1 = 1'b0; input_stream_stopped = 1'b1; m_ready = 1'b1; debug_ready = 1'b1;
        expected_count = 64;
        while (output_count < expected_count) @(negedge clk);
        while (!m4_idle) @(negedge clk);

        // Negative physical-source case: source changes despite ready low.
        clear_pipeline();
        initialize_phase(5); mode = 2'd0; input_stream_stopped = 1'b0; neg_accepted = 0;
        @(negedge clk); file_valid = 1'b1; m_ready = 1'b0; debug_ready = 1'b0;
        for (integer u = 0; u < 140; u = u + 1) begin
            file_data = $signed(u - 70); file_index = u; file_source = 2'd3; file_m3 = 32'd77; file_m4 = 32'd88;
            @(negedge clk);
        end
        file_valid = 1'b0; input_stream_stopped = 1'b1; m_ready = 1'b1; debug_ready = 1'b1;
        expected_count = neg_accepted;
        while (output_count < expected_count) @(negedge clk);
        while (!m4_idle) @(negedge clk);
        if (nonpausable_drop_count == 0) begin errors = errors + 1; phase_count_errors = phase_count_errors + 1; end
        if (output_count != neg_accepted) begin errors = errors + 1; phase_count_errors = phase_count_errors + 1; end
        if (debug_drop_count == 0) begin errors = errors + 1; phase_count_errors = phase_count_errors + 1; end

        report_fd = $fopen(report_path, "w");
        $fdisplay(report_fd, "RAW_LATENCY=%0d", measured_latency[0]);
        $fdisplay(report_fd, "DC_ONLY_LATENCY=%0d", measured_latency[1]);
        $fdisplay(report_fd, "FIR_ONLY_LATENCY=%0d", measured_latency[2]);
        $fdisplay(report_fd, "DC_FIR_LATENCY=%0d", measured_latency[3]);
        $fdisplay(report_fd, "STALL_CYCLES=%0d", stall_cycles);
        $fdisplay(report_fd, "DEBUG_DROP_EVENTS=%0d", debug_drop_count);
        $fdisplay(report_fd, "NONPAUSABLE_DROP_OBSERVATIONS=%0d", nonpausable_drop_count);
        $fdisplay(report_fd, "SATURATION_COMMIT_EVENTS=%0d", saturation_commit_count);
        $fdisplay(report_fd, "STALL_STABILITY_ERRORS=%0d", stall_stability_errors);
        $fdisplay(report_fd, "DEBUG_ALIGNMENT_ERRORS=%0d", debug_alignment_errors);
        $fdisplay(report_fd, "DEBUG_ORDER_ERRORS=%0d", debug_order_errors);
        $fdisplay(report_fd, "PHASE_COUNT_ERRORS=%0d", phase_count_errors);
        $fdisplay(report_fd, "ERRORS=%0d", errors);
        if (errors == 0) begin
            $fdisplay(report_fd, "BIT_ACCURATE_FOUR_MODE_PASS=1");
            $fdisplay(report_fd, "M1_CANONICAL_SOURCE_PASS=1");
            $fdisplay(report_fd, "DEBUG_NONBLOCKING_PASS=1");
            $fdisplay(report_fd, "UNPAUSABLE_NEGATIVE_TEST_PASS=1");
            $fdisplay(report_fd, "STALL_ALIGNMENT_TEST_PASS=1");
            $fdisplay(report_fd, "PIPELINE_DRAIN_TEST_PASS=1");
            $fdisplay(report_fd, "M4_UNIT_READY=1");
            $display("STALL_ALIGNMENT_TEST_PASS PIPELINE_DRAIN_TEST_PASS M4_UNIT_READY");
        end else begin
            $fdisplay(report_fd, "M4_UNIT_READY=0");
            $fatal(1, "M4 pipeline regression errors=%0d", errors);
        end
        $fclose(report_fd);
        $finish;
    end

    initial begin
        #3000000;
        $fatal(1, "M4 pipeline testbench watchdog timeout");
    end
endmodule
