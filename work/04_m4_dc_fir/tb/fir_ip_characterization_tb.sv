`timescale 1ns/1ps

module fir_ip_characterization_tb;
    logic aclk = 1'b0;
    logic aresetn = 1'b0;
    logic s_axis_data_tvalid = 1'b0;
    wire  s_axis_data_tready;
    logic signed [23:0] s_axis_data_tdata = '0;
    wire  m_axis_data_tvalid;
    logic m_axis_data_tready = 1'b0;
    wire signed [39:0] m_axis_data_tdata;

    integer cycle_q;
    integer input_count_q;
    integer output_count_q;
    integer first_input_cycle_q;
    integer first_output_cycle_q;
    integer latency_observed;
    integer inflight_capacity_observed;
    integer errors_q;
    integer phase_q;
    integer signed input_mem [0:511];
    logic output_stall_prev_q;
    logic signed [39:0] output_stall_data_q;
    string report_path;
    integer report_fd;

    always #10 aclk = ~aclk;

    m4_fir_char dut (
        .aresetn(aresetn),
        .aclk(aclk),
        .s_axis_data_tvalid(s_axis_data_tvalid),
        .s_axis_data_tready(s_axis_data_tready),
        .s_axis_data_tdata(s_axis_data_tdata),
        .m_axis_data_tvalid(m_axis_data_tvalid),
        .m_axis_data_tready(m_axis_data_tready),
        .m_axis_data_tdata(m_axis_data_tdata)
    );

    function integer signed coefficient(input integer index);
        begin
            case (index)
                0: coefficient=1; 1: coefficient=5; 2: coefficient=9; 3: coefficient=5;
                4: coefficient=-13; 5: coefficient=-38; 6: coefficient=-43; 7: coefficient=4;
                8: coefficient=94; 9: coefficient=153; 10: coefficient=82; 11: coefficient=-139;
                12: coefficient=-366; 13: coefficient=-346; 14: coefficient=60; 15: coefficient=649;
                16: coefficient=896; 17: coefficient=351; 18: coefficient=-839; 19: coefficient=-1777;
                20: coefficient=-1383; 21: coefficient=588; 22: coefficient=2911; 23: coefficient=3431;
                24: coefficient=756; 25: coefficient=-4071; 26: coefficient=-7406; 27: coefficient=-4995;
                28: coefficient=4949; 29: coefficient=19743; 30: coefficient=33062; 31: coefficient=38406;
                32: coefficient=33062; 33: coefficient=19743; 34: coefficient=4949; 35: coefficient=-4995;
                36: coefficient=-7406; 37: coefficient=-4071; 38: coefficient=756; 39: coefficient=3431;
                40: coefficient=2911; 41: coefficient=588; 42: coefficient=-1383; 43: coefficient=-1777;
                44: coefficient=-839; 45: coefficient=351; 46: coefficient=896; 47: coefficient=649;
                48: coefficient=60; 49: coefficient=-346; 50: coefficient=-366; 51: coefficient=-139;
                52: coefficient=82; 53: coefficient=153; 54: coefficient=94; 55: coefficient=4;
                56: coefficient=-43; 57: coefficient=-38; 58: coefficient=-13; 59: coefficient=5;
                60: coefficient=9; 61: coefficient=5; 62: coefficient=1;
                default: coefficient=0;
            endcase
        end
    endfunction

    function integer signed stimulus(input integer index, input integer phase);
        begin
            if (phase == 1)
                stimulus = (index == 0) ? 1 : 0;
            else
                stimulus = ((index * 37 + 11) % 1024) - 512;
        end
    endfunction

    function automatic signed [23:0] packed_stimulus(input integer index, input integer phase);
        integer signed value;
        begin
            value = stimulus(index, phase);
            packed_stimulus = {{7{value[16]}}, value[16:0]};
        end
    endfunction

    integer k;
    integer source_index;
    longint signed expected_acc;
    longint signed observed_acc;
    always @(posedge aclk) begin
        if (!aresetn) begin
            cycle_q <= 0;
            input_count_q <= 0;
            output_count_q <= 0;
            first_input_cycle_q <= -1;
            first_output_cycle_q <= -1;
            output_stall_prev_q <= 1'b0;
            output_stall_data_q <= '0;
        end else begin
            cycle_q <= cycle_q + 1;
            if (s_axis_data_tvalid && s_axis_data_tready) begin
                input_mem[input_count_q] = $signed(s_axis_data_tdata[16:0]);
                if (input_count_q == 0)
                    first_input_cycle_q <= cycle_q;
                input_count_q <= input_count_q + 1;
            end
            if (m_axis_data_tvalid && !m_axis_data_tready) begin
                if (output_stall_prev_q && m_axis_data_tdata !== output_stall_data_q) begin
                    $display("FIR_STALL_STABILITY_FAIL cycle=%0d", cycle_q);
                    errors_q = errors_q + 1;
                end
                output_stall_prev_q <= 1'b1;
                output_stall_data_q <= m_axis_data_tdata;
            end else begin
                output_stall_prev_q <= 1'b0;
            end
            if (m_axis_data_tvalid && m_axis_data_tready) begin
                if (output_count_q == 0)
                    first_output_cycle_q <= cycle_q;
                expected_acc = 0;
                for (k = 0; k < 63; k = k + 1) begin
                    source_index = output_count_q - k;
                    if (source_index >= 0 && source_index < input_count_q)
                        expected_acc = expected_acc + input_mem[source_index] * coefficient(k);
                end
                observed_acc = $signed(m_axis_data_tdata[34:0]);
                if (observed_acc !== expected_acc) begin
                    $display("FIR_DATA_FAIL phase=%0d output=%0d expected=%0d observed=%0d", phase_q, output_count_q, expected_acc, observed_acc);
                    errors_q = errors_q + 1;
                end
                output_count_q <= output_count_q + 1;
            end
        end
    end

    task automatic reset_dut;
        begin
            @(negedge aclk);
            aresetn = 1'b0;
            s_axis_data_tvalid = 1'b0;
            s_axis_data_tdata = '0;
            m_axis_data_tready = 1'b0;
            repeat (12) @(posedge aclk);
            @(negedge aclk);
            aresetn = 1'b1;
            repeat (4) @(posedge aclk);
        end
    endtask

    task automatic send_sequence(input integer count, input integer phase);
        integer sent;
        begin
            sent = 0;
            @(negedge aclk);
            s_axis_data_tvalid = 1'b1;
            s_axis_data_tdata = packed_stimulus(0, phase);
            while (sent < count) begin
                @(posedge aclk);
                if (s_axis_data_tvalid && s_axis_data_tready)
                    sent = sent + 1;
                @(negedge aclk);
                if (sent < count)
                    s_axis_data_tdata = packed_stimulus(sent, phase);
            end
            s_axis_data_tvalid = 1'b0;
            s_axis_data_tdata = '0;
        end
    endtask

    integer sent;
    integer hold_cycles;
    initial begin
        errors_q = 0;
        latency_observed = -1;
        inflight_capacity_observed = -1;
        phase_q = 1;
        reset_dut();
        m_axis_data_tready = 1'b1;
        send_sequence(96, 1);
        wait (output_count_q == 96);
        repeat (3) @(posedge aclk);
        latency_observed = first_output_cycle_q - first_input_cycle_q;
        if (latency_observed <= 0) begin
            $display("FIR_LATENCY_FAIL latency=%0d", latency_observed);
            errors_q = errors_q + 1;
        end

        phase_q = 2;
        reset_dut();
        sent = 0;
        @(negedge aclk);
        s_axis_data_tvalid = 1'b1;
        s_axis_data_tdata = packed_stimulus(0, 2);
        while ((sent == 0) || s_axis_data_tready) begin
            @(posedge aclk);
            if (s_axis_data_tvalid && s_axis_data_tready)
                sent = sent + 1;
            @(negedge aclk);
            s_axis_data_tdata = packed_stimulus(sent, 2);
            if (sent >= 256) begin
                $display("FIR_CAPACITY_UNBOUNDED_FAIL");
                errors_q = errors_q + 1;
                break;
            end
        end
        inflight_capacity_observed = sent;
        hold_cycles = 0;
        while (hold_cycles < 8) begin
            @(posedge aclk);
            if (s_axis_data_tready) begin
                $display("FIR_READY_REASSERTED_WITHOUT_DRAIN_FAIL");
                errors_q = errors_q + 1;
            end
            hold_cycles = hold_cycles + 1;
        end
        @(negedge aclk);
        m_axis_data_tready = 1'b1;
        while (sent < 256) begin
            @(posedge aclk);
            if (s_axis_data_tvalid && s_axis_data_tready)
                sent = sent + 1;
            @(negedge aclk);
            if (sent < 256)
                s_axis_data_tdata = packed_stimulus(sent, 2);
        end
        s_axis_data_tvalid = 1'b0;
        s_axis_data_tdata = '0;
        wait (output_count_q == 256);
        repeat (5) @(posedge aclk);

        if (!$value$plusargs("REPORT_PATH=%s", report_path))
            report_path = "fir_characterization_observed.txt";
        report_fd = $fopen(report_path, "w");
        if (report_fd == 0) begin
            $display("FIR_REPORT_OPEN_FAIL path=%s", report_path);
            $fatal(1);
        end
        $fwrite(report_fd, "FIR_PIPELINE_LATENCY_CYCLES=%0d\n", latency_observed);
        $fwrite(report_fd, "FIR_INFLIGHT_CAPACITY=%0d\n", inflight_capacity_observed);
        $fwrite(report_fd, "FIR_INPUT_WIDTH=17\n");
        $fwrite(report_fd, "FIR_OUTPUT_WIDTH=35\n");
        $fwrite(report_fd, "INPUT_TREADY_PRESENT=1\n");
        $fwrite(report_fd, "OUTPUT_TREADY_PRESENT=1\n");
        $fwrite(report_fd, "UNIFIED_ACLKEN_PRESENT=0\n");
        $fwrite(report_fd, "STALL_STABILITY_PASS=%0d\n", errors_q == 0);
        $fwrite(report_fd, "NO_LOSS_DUPLICATION_PASS=%0d\n", errors_q == 0);
        $fwrite(report_fd, "FIR_IP_FLOW_CONTROL_CHARACTERIZED=%0d\n", errors_q == 0);
        $fclose(report_fd);
        if (errors_q != 0)
            $fatal(1, "FIR_IP_CHARACTERIZATION_FAIL errors=%0d", errors_q);
        $display("FIR_IP_CHARACTERIZATION_PASS latency=%0d capacity=%0d", latency_observed, inflight_capacity_observed);
        $finish;
    end

    initial begin
        #2000000;
        $fatal(1, "FIR_IP_CHARACTERIZATION_TIMEOUT");
    end
endmodule
