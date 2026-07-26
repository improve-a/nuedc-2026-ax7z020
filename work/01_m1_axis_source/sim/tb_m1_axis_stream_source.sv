`timescale 1ns/1ps

module tb_m1_axis_stream_source;
    import m1_axis_source_pkg::*;

    localparam integer DATA_W = 32;
    localparam integer PRBS_W = 31;
    localparam integer WATCHDOG_EDGES = 20000;

    logic clk = 1'b0;
    logic rst = 1'b1;
    logic start_i = 1'b0;
    logic [2:0] mode_i = M1_MODE_COUNTER;
    logic [DATA_W-1:0] fixed_value_i = '0;
    logic [DATA_W-1:0] counter_init_i = '0;
    logic [PRBS_W-1:0] prbs_seed_i = 31'h1;
    logic [DATA_W-1:0] m_axis_tdata;
    logic m_axis_tvalid;
    logic m_axis_tready = 1'b0;
    logic m_axis_tlast;
    logic running_o;

    logic [31:0] sb_run_fires;
    logic [31:0] sb_run_stalls;
    logic [31:0] sb_run_starts;

    string case_id;
    logic [31:0] case_seed;
    integer case_total_fires;
    integer case_total_stalls;
    integer case_total_loads;
    integer case_total_accepts;
    integer case_clock_edges;
    logic [31:0] ready_signature;
    integer pass_fd;

    always #5 clk = ~clk;

    m1_axis_stream_source #(
        .DATA_W(DATA_W),
        .PRBS_W(PRBS_W)
    ) dut (
        .clk(clk),
        .rst(rst),
        .start_i(start_i),
        .mode_i(mode_i),
        .fixed_value_i(fixed_value_i),
        .counter_init_i(counter_init_i),
        .prbs_seed_i(prbs_seed_i),
        .m_axis_tdata(m_axis_tdata),
        .m_axis_tvalid(m_axis_tvalid),
        .m_axis_tready(m_axis_tready),
        .m_axis_tlast(m_axis_tlast),
        .running_o(running_o)
    );

    m1_axis_scoreboard #(
        .DATA_W(DATA_W),
        .PRBS_W(PRBS_W)
    ) scoreboard (
        .clk(clk),
        .rst(rst),
        .start_i(start_i),
        .mode_i(mode_i),
        .fixed_value_i(fixed_value_i),
        .counter_init_i(counter_init_i),
        .prbs_seed_i(prbs_seed_i),
        .m_axis_tdata(m_axis_tdata),
        .m_axis_tvalid(m_axis_tvalid),
        .m_axis_tready(m_axis_tready),
        .m_axis_tlast(m_axis_tlast),
        .run_fire_count_o(sb_run_fires),
        .run_stall_count_o(sb_run_stalls),
        .run_start_count_o(sb_run_starts)
    );

    m1_axis_stream_checker #(
        .DATA_W(DATA_W),
        .PRBS_W(PRBS_W)
    ) u_checker (
        .clk(clk),
        .rst(rst),
        .start_i(start_i),
        .mode_i(mode_i),
        .fixed_value_i(fixed_value_i),
        .counter_init_i(counter_init_i),
        .prbs_seed_i(prbs_seed_i),
        .m_axis_tdata(m_axis_tdata),
        .m_axis_tvalid(m_axis_tvalid),
        .m_axis_tready(m_axis_tready),
        .m_axis_tlast(m_axis_tlast),
        .running_i(running_o),
        .accepted_start_event_i(dut.accepted_start_event),
        .axis_fire_i(dut.axis_fire),
        .pattern_load_i(dut.pattern_load),
        .pattern_advance_i(dut.pattern_advance),
        .counter_state_i(dut.u_pattern_engine.counter_state),
        .prbs_state_i(dut.u_pattern_engine.prbs_state)
    );

    always @(posedge clk) begin
        case_clock_edges = case_clock_edges + 1;
        if (!rst && m_axis_tvalid && m_axis_tready)
            case_total_fires = case_total_fires + 1;
        if (!rst && m_axis_tvalid && !m_axis_tready)
            case_total_stalls = case_total_stalls + 1;
        if (dut.pattern_load)
            case_total_loads = case_total_loads + 1;
        if (dut.accepted_start_event)
            case_total_accepts = case_total_accepts + 1;
        ready_signature = {ready_signature[30:0], ready_signature[31] ^ m_axis_tready};
        if (case_clock_edges > WATCHDOG_EDGES)
            $fatal(1, "%s global watchdog exceeded %0d rising edges", case_id, WATCHDOG_EDGES);
    end

    function automatic logic [31:0] ready_lfsr_next(input logic [31:0] state);
        ready_lfsr_next = {state[30:0], state[31] ^ state[21] ^ state[1] ^ state[0]};
    endfunction

    task automatic apply_reset;
        begin
            @(negedge clk);
            rst = 1'b1;
            start_i = 1'b0;
            m_axis_tready = 1'b0;
            #1;
            if (m_axis_tvalid !== 1'b0 || m_axis_tdata !== 32'd0 ||
                m_axis_tlast !== 1'b0 || running_o !== 1'b0)
                $fatal(1, "%s immediate reset output mismatch", case_id);
            repeat (2) @(posedge clk);
            @(negedge clk);
            rst = 1'b0;
            @(posedge clk);
            #1;
            if (m_axis_tvalid !== 1'b0 || m_axis_tdata !== 32'd0 ||
                m_axis_tlast !== 1'b0 || running_o !== 1'b0)
                $fatal(1, "%s idle-after-reset output mismatch", case_id);
        end
    endtask

    task automatic start_run(
        input logic [2:0] mode,
        input logic [31:0] fixed_value,
        input logic [31:0] counter_init,
        input logic [30:0] prbs_seed,
        input logic ready_before_start,
        input integer start_high_edges
    );
        integer i;
        integer accepts_before;
        integer loads_before;
        begin
            @(negedge clk);
            mode_i = mode;
            fixed_value_i = fixed_value;
            counter_init_i = counter_init;
            prbs_seed_i = prbs_seed;
            m_axis_tready = ready_before_start;
            start_i = 1'b1;
            accepts_before = case_total_accepts;
            loads_before = case_total_loads;
            for (i = 0; i < start_high_edges; i = i + 1) begin
                @(posedge clk);
                #1;
                if (i == 0) begin
                    if (case_total_accepts != accepts_before + 1 || case_total_loads != loads_before + 1)
                        $fatal(1, "%s start was not accepted/loaded exactly once at first edge", case_id);
                end else begin
                    if (case_total_accepts != accepts_before + 1 || case_total_loads != loads_before + 1)
                        $fatal(1, "%s held start was accepted or loaded more than once", case_id);
                end
            end
            @(negedge clk);
            start_i = 1'b0;
        end
    endtask

    task automatic wait_total_fires(input integer target);
        integer waited;
        begin
            waited = 0;
            while (case_total_fires < target) begin
                @(posedge clk);
                #1;
                waited = waited + 1;
                if (waited > WATCHDOG_EDGES)
                    $fatal(1, "%s transfer watchdog target=%0d actual=%0d", case_id, target, case_total_fires);
            end
            if (case_total_fires != target)
                $fatal(1, "%s transfer count overshot target=%0d actual=%0d", case_id, target, case_total_fires);
        end
    endtask

    task automatic drive_periodic_until(
        input integer target,
        input integer high_cycles,
        input integer low_cycles
    );
        integer cycle_index;
        integer period;
        begin
            cycle_index = 0;
            period = high_cycles + low_cycles;
            while (case_total_fires < target) begin
                @(negedge clk);
                m_axis_tready = ((cycle_index % period) < high_cycles);
                cycle_index = cycle_index + 1;
            end
        end
    endtask

    task automatic drive_random_until(
        input integer target,
        input logic [31:0] seed,
        output logic [31:0] local_signature
    );
        logic [31:0] state;
        logic ready_value;
        begin
            state = seed;
            local_signature = 32'h0000_0000;
            while (case_total_fires < target) begin
                @(negedge clk);
                state = ready_lfsr_next(state);
                ready_value = state[0] | state[5];
                m_axis_tready = ready_value;
                local_signature = {local_signature[30:0], local_signature[31] ^ ready_value};
            end
        end
    endtask

    task automatic pulse_start_while_running;
        integer accepts_before;
        integer loads_before;
        begin
            accepts_before = case_total_accepts;
            loads_before = case_total_loads;
            @(negedge clk);
            start_i = 1'b1;
            @(posedge clk);
            #1;
            @(negedge clk);
            start_i = 1'b0;
            if (case_total_accepts != accepts_before || case_total_loads != loads_before)
                $fatal(1, "%s running start pulse changed accept/load counts", case_id);
            if (!m_axis_tvalid)
                $fatal(1, "%s running start pulse dropped TVALID", case_id);
        end
    endtask

    task automatic finish_case(input integer target);
        begin
            #1;
            if (case_total_fires != target)
                $fatal(1, "%s final transfer mismatch target=%0d actual=%0d",
                       case_id, target, case_total_fires);
            if (m_axis_tlast !== 1'b0)
                $fatal(1, "%s final TLAST was not zero", case_id);
            $display("M1B_CASE_STATS case=%s seed=%08h target=%0d actual=%0d stalls=%0d ready_signature=%08h",
                     case_id, case_seed, target, case_total_fires,
                     case_total_stalls, ready_signature);
            pass_fd = $fopen("m1b_test.pass", "w");
            if (pass_fd == 0)
                $fatal(1, "%s unable to create PASS sentinel", case_id);
            $fdisplay(pass_fd, "CASE=%s RESULT=PASS TARGET=%0d ACTUAL=%0d STALLS=%0d SEED=%08h",
                      case_id, target, case_total_fires, case_total_stalls, case_seed);
            $fclose(pass_fd);
            $display("%s_PASS", case_id);
            $finish;
        end
    endtask

    task automatic run_tc01;
        begin
            apply_reset();
            start_run(M1_MODE_COUNTER, 0, 32'h1020_3040, 31'h1, 1'b1, 1);
            wait_total_fires(16);
            if (case_total_stalls != 0) $fatal(1, "%s unexpected stalls", case_id);
            finish_case(16);
        end
    endtask

    task automatic run_tc02;
        begin
            apply_reset();
            start_run(M1_MODE_PRBS31, 0, 0, 31'h1234_5678, 1'b1, 1);
            wait_total_fires(16);
            if (case_total_stalls != 0) $fatal(1, "%s unexpected stalls", case_id);
            finish_case(16);
        end
    endtask

    task automatic run_tc03;
        begin
            apply_reset();
            start_run(M1_MODE_COUNTER, 0, 32'h0102_0304, 31'h1, 1'b0, 1);
            drive_periodic_until(24, 3, 2);
            if (case_total_stalls == 0) $fatal(1, "%s periodic test produced no stall", case_id);
            finish_case(24);
        end
    endtask

    task automatic run_tc04;
        logic [31:0] signature_a;
        logic [31:0] signature_b;
        integer stalls_before;
        integer stalls_a;
        integer stalls_b;
        begin
            apply_reset();
            stalls_before = case_total_stalls;
            start_run(M1_MODE_COUNTER, 0, 32'h3141_5926, 31'h1, 1'b0, 1);
            drive_random_until(64, case_seed, signature_a);
            stalls_a = case_total_stalls - stalls_before;

            apply_reset();
            stalls_before = case_total_stalls;
            start_run(M1_MODE_COUNTER, 0, 32'h3141_5926, 31'h1, 1'b0, 1);
            drive_random_until(128, case_seed, signature_b);
            stalls_b = case_total_stalls - stalls_before;

            if (signature_a !== signature_b || stalls_a != stalls_b || stalls_a == 0)
                $fatal(1, "%s same-seed repeat mismatch sig=%08h/%08h stalls=%0d/%0d",
                       case_id, signature_a, signature_b, stalls_a, stalls_b);
            finish_case(128);
        end
    endtask

    task automatic run_tc05;
        logic [31:0] signature;
        begin
            apply_reset();
            start_run(M1_MODE_PRBS31, 0, 0, 31'h2468_ACE1, 1'b0, 1);
            drive_random_until(64, case_seed, signature);
            if (case_total_stalls == 0 || signature == 0)
                $fatal(1, "%s second-seed random test lacked variation", case_id);
            finish_case(64);
        end
    endtask

    task automatic run_tc06;
        integer i;
        logic [31:0] held_data;
        begin
            apply_reset();
            start_run(M1_MODE_COUNTER, 0, 32'h89AB_CDEF, 31'h1, 1'b0, 1);
            held_data = m_axis_tdata;
            for (i = 0; i < 128; i = i + 1) begin
                @(posedge clk);
                #1;
                if (!m_axis_tvalid || m_axis_tdata !== held_data || m_axis_tlast !== 1'b0)
                    $fatal(1, "%s long stall changed output at cycle %0d", case_id, i);
            end
            if (case_total_stalls != 128)
                $fatal(1, "%s expected 128 stalls actual=%0d", case_id, case_total_stalls);
            @(negedge clk);
            m_axis_tready = 1'b1;
            wait_total_fires(8);
            finish_case(8);
        end
    endtask

    task automatic run_tc07;
        integer previous_count;
        begin
            apply_reset();
            start_run(M1_MODE_COUNTER, 0, 32'h0000_1000, 31'h1, 1'b1, 1);
            previous_count = case_total_fires;
            while (case_total_fires < 32) begin
                @(posedge clk);
                #1;
                if (case_total_fires != previous_count + 1)
                    $fatal(1, "%s continuous ready inserted a bubble", case_id);
                previous_count = case_total_fires;
            end
            finish_case(32);
        end
    endtask

    task automatic run_tc08;
        begin
            apply_reset();
            start_run(M1_MODE_COUNTER, 0, 32'h1111_0000, 31'h1, 1'b1, 1);
            wait_total_fires(4);
            apply_reset();
            start_run(M1_MODE_COUNTER, 0, 32'h2222_1000, 31'h1, 1'b1, 1);
            wait_total_fires(12);
            finish_case(12);
        end
    endtask

    task automatic run_tc09;
        integer i;
        logic [31:0] held_data;
        begin
            apply_reset();
            start_run(M1_MODE_PRBS31, 0, 0, 31'h1111_1111, 1'b1, 1);
            wait_total_fires(2);
            @(negedge clk);
            m_axis_tready = 1'b0;
            held_data = m_axis_tdata;
            for (i = 0; i < 8; i = i + 1) begin
                @(posedge clk);
                #1;
                if (!m_axis_tvalid || m_axis_tdata !== held_data)
                    $fatal(1, "%s pre-reset stall changed output", case_id);
            end
            apply_reset();
            start_run(M1_MODE_PRBS31, 0, 0, 31'h2222_2222, 1'b1, 1);
            wait_total_fires(10);
            finish_case(10);
        end
    endtask

    task automatic run_tc10;
        logic [31:0] held_data;
        logic held_valid;
        logic held_last;
        integer fires_before;
        begin
            apply_reset();
            start_run(M1_MODE_FIXED, 32'hA55A_3CC3, 0, 31'h1, 1'b0, 1);
            held_data = m_axis_tdata;
            held_valid = m_axis_tvalid;
            held_last = m_axis_tlast;
            fires_before = case_total_fires;
            #2;
            m_axis_tready = 1'b1;
            #1;
            if (m_axis_tdata !== held_data || m_axis_tvalid !== held_valid || m_axis_tlast !== held_last)
                $fatal(1, "%s mid-cycle ready toggle changed output", case_id);
            if (case_total_fires != fires_before)
                $fatal(1, "%s mid-cycle ready toggle was counted before a rising edge", case_id);
            wait_total_fires(8);
            finish_case(8);
        end
    endtask

    task automatic run_tc11;
        begin
            apply_reset();
            start_run(M1_MODE_FIXED, 32'hC0DE_C0DE, 0, 31'h1, 1'b0, 1);
            drive_periodic_until(16, 2, 3);
            if (case_total_stalls == 0) $fatal(1, "%s fixed test produced no stall", case_id);
            finish_case(16);
        end
    endtask

    task automatic run_tc12;
        logic [31:0] signature;
        begin
            apply_reset();
            start_run(M1_MODE_IMPULSE, 32'h7FFF_0001, 0, 31'h1, 1'b0, 1);
            drive_random_until(16, case_seed, signature);
            if (case_total_stalls == 0) $fatal(1, "%s impulse test produced no stall", case_id);
            finish_case(16);
        end
    endtask

    task automatic run_tc13;
        integer accepts_before;
        integer loads_before;
        begin
            apply_reset();
            start_run(M1_MODE_COUNTER, 0, 32'h0000_4000, 31'h1, 1'b1, 1);
            wait_total_fires(4);
            pulse_start_while_running();
            wait_total_fires(16);

            apply_reset();
            accepts_before = case_total_accepts;
            loads_before = case_total_loads;
            start_run(M1_MODE_IMPULSE, 32'h55AA_00FF, 0, 31'h1, 1'b1, 4);
            if (case_total_accepts != accepts_before + 1 || case_total_loads != loads_before + 1)
                $fatal(1, "%s held-high start acceptance mismatch", case_id);
            wait_total_fires(32);
            if (case_total_accepts != 2 || case_total_loads != 2)
                $fatal(1, "%s expected exactly two accepted starts/loads across resets", case_id);
            finish_case(32);
        end
    endtask

    task automatic run_tc14;
        begin
            apply_reset();
            start_run(M1_MODE_FIXED, 32'h1122_3344, 32'hAAAA_AAAA, 31'h1111, 1'b1, 1);
            wait_total_fires(4);
            @(negedge clk);
            mode_i = M1_MODE_PRBS31;
            fixed_value_i = 32'hDEAD_BEEF;
            counter_init_i = 32'h5555_5555;
            prbs_seed_i = 31'h1234_5678;
            wait_total_fires(16);

            apply_reset();
            start_run(M1_MODE_COUNTER, 32'h0101_0101, 32'h8000_0100, 31'h1, 1'b1, 1);
            wait_total_fires(20);
            @(negedge clk);
            mode_i = M1_MODE_FIXED;
            fixed_value_i = 32'hCAFE_BABE;
            counter_init_i = 32'h0000_0000;
            prbs_seed_i = 31'h7654_3210;
            wait_total_fires(32);
            finish_case(32);
        end
    endtask

    task automatic run_tc15;
        integer fires_before;
        begin
            apply_reset();
            @(negedge clk);
            mode_i = M1_MODE_COUNTER;
            fixed_value_i = 0;
            counter_init_i = 32'h7654_3210;
            prbs_seed_i = 31'h1;
            m_axis_tready = 1'b1;
            start_i = 1'b1;
            fires_before = case_total_fires;
            @(posedge clk);
            #1;
            if (case_total_fires != fires_before)
                $fatal(1, "%s accepted-start edge was incorrectly counted as transfer", case_id);
            if (!m_axis_tvalid || m_axis_tdata !== 32'h7654_3210)
                $fatal(1, "%s first word not visible immediately after accepted-start edge", case_id);
            @(negedge clk);
            start_i = 1'b0;
            @(posedge clk);
            #1;
            if (case_total_fires != fires_before + 1)
                $fatal(1, "%s first transfer did not occur at K+1 rising edge", case_id);
            if (m_axis_tdata !== 32'h7654_3211)
                $fatal(1, "%s output slot did not advance to second word after first transfer", case_id);
            wait_total_fires(8);
            finish_case(8);
        end
    endtask

    initial begin
        case_total_fires = 0;
        case_total_stalls = 0;
        case_total_loads = 0;
        case_total_accepts = 0;
        case_clock_edges = 0;
        ready_signature = 32'h0000_0000;
        case_seed = 32'h0000_0000;

        if (!$value$plusargs("M1_CASE=%s", case_id))
            $fatal(1, "M1_CASE plusarg is required");
        if (!$value$plusargs("M1_SEED=%h", case_seed))
            case_seed = 32'h0000_0000;

        case (case_id)
            "M1B_TC01_ALWAYS_READY_COUNTER":                    run_tc01();
            "M1B_TC02_ALWAYS_READY_PRBS":                       run_tc02();
            "M1B_TC03_PERIODIC_BACKPRESSURE":                   run_tc03();
            "M1B_TC04_RANDOM_BACKPRESSURE_FIXED_SEED":          run_tc04();
            "M1B_TC05_RANDOM_BACKPRESSURE_SECOND_SEED":         run_tc05();
            "M1B_TC06_LONG_STALL_STABILITY":                    run_tc06();
            "M1B_TC07_BACK_TO_BACK_THROUGHPUT":                 run_tc07();
            "M1B_TC08_RESET_WHILE_STREAMING":                   run_tc08();
            "M1B_TC09_RESET_WHILE_STALLED":                     run_tc09();
            "M1B_TC10_MIDCYCLE_READY_TOGGLE":                   run_tc10();
            "M1B_TC11_FIXED_CODE_BACKPRESSURE":                 run_tc11();
            "M1B_TC12_IMPULSE_BACKPRESSURE":                    run_tc12();
            "M1B_TC13_START_WHILE_RUNNING_IGNORED":             run_tc13();
            "M1B_TC14_RUNTIME_CONFIG_CHANGE_IGNORED":           run_tc14();
            "M1B_TC15_READY_HIGH_DURING_START_NO_EARLY_TRANSFER": run_tc15();
            default: $fatal(1, "Unknown M1-B case: %s", case_id);
        endcase
    end
endmodule
