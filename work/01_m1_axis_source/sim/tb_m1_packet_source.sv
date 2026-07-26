`timescale 1ns/1ps

module tb_m1_packet_source;
    import m1_axis_source_pkg::*;

    localparam integer DATA_W = 32;
    localparam integer PRBS_W = 31;
    localparam integer MAX_PACKET_WORDS = 4096;
    localparam integer PACKET_SEQ_W = 32;
    localparam integer PACKET_WORDS_W = $clog2(MAX_PACKET_WORDS + 1);
    localparam integer WATCHDOG_EDGES = 30000;

    logic clk = 1'b0;
    logic rst = 1'b1;
    logic cfg_commit_i = 1'b0;
    logic start_i = 1'b0;
    logic stop_i = 1'b0;
    logic [2:0] mode_i = M1_MODE_COUNTER;
    logic [DATA_W-1:0] fixed_value_i = '0;
    logic [DATA_W-1:0] counter_init_i = '0;
    logic [PRBS_W-1:0] prbs_seed_i = 31'h1;
    logic [PACKET_WORDS_W-1:0] packet_words_i = 1;
    logic continuous_i = 1'b0;
    logic [31:0] config_version_i = 32'd1;
    logic [DATA_W-1:0] m_axis_tdata;
    logic m_axis_tvalid;
    logic m_axis_tready = 1'b0;
    logic m_axis_tlast;
    logic running_o;
    logic [PACKET_SEQ_W-1:0] packet_seq_o;
    logic commit_accept_o;
    logic config_apply_o;
    logic commit_conflict_o;
    logic pending_valid_o;
    logic active_config_valid_o;
    logic [31:0] active_config_version_o;
    logic idle_o;
    logic stop_pending_o;
    logic [63:0] total_transfer_count_o;
    logic [PACKET_WORDS_W-1:0] last_completed_words_o;

    integer total_fires;
    integer total_packets;
    integer total_stalls;
    integer clock_edges;
    reg [31:0] ready_signature;
    reg [31:0] case_seed;
    string case_id;

    always #5 clk = ~clk;

    m1_packet_source #(
        .DATA_W(DATA_W),
        .MAX_PACKET_WORDS(MAX_PACKET_WORDS),
        .PRBS_W(PRBS_W),
        .PACKET_SEQ_W(PACKET_SEQ_W)
    ) dut (
        .clk(clk),.rst(rst),.cfg_commit_i(cfg_commit_i),.start_i(start_i),.stop_i(stop_i),.mode_i(mode_i),
        .fixed_value_i(fixed_value_i),.counter_init_i(counter_init_i),
        .prbs_seed_i(prbs_seed_i),.packet_words_i(packet_words_i),
        .continuous_i(continuous_i),.config_version_i(config_version_i),.m_axis_tdata(m_axis_tdata),
        .m_axis_tvalid(m_axis_tvalid),.m_axis_tready(m_axis_tready),
        .m_axis_tlast(m_axis_tlast),.commit_accept_o(commit_accept_o),.config_apply_o(config_apply_o),
        .commit_conflict_o(commit_conflict_o),.pending_valid_o(pending_valid_o),
        .active_config_valid_o(active_config_valid_o),.active_config_version_o(active_config_version_o),
        .busy_o(running_o),.idle_o(idle_o),.stop_pending_o(stop_pending_o),.packet_seq_o(packet_seq_o),
        .total_transfer_count_o(total_transfer_count_o),.last_completed_words_o(last_completed_words_o)
    );

    m1c_packet_scoreboard #(
        .DATA_W(DATA_W),.MAX_PACKET_WORDS(MAX_PACKET_WORDS),
        .PRBS_W(PRBS_W),.PACKET_SEQ_W(PACKET_SEQ_W)
    ) u_scoreboard (
        .clk(clk),.rst(rst),.start_i(start_i),.mode_i(mode_i),
        .fixed_value_i(fixed_value_i),.counter_init_i(counter_init_i),
        .prbs_seed_i(prbs_seed_i),.packet_words_i(packet_words_i),
        .continuous_i(continuous_i),.m_axis_tdata(m_axis_tdata),
        .m_axis_tvalid(m_axis_tvalid),.m_axis_tready(m_axis_tready),
        .m_axis_tlast(m_axis_tlast),.running_i(running_o),.packet_seq_i(packet_seq_o)
    );

    m1c_packet_checker #(
        .DATA_W(DATA_W),.MAX_PACKET_WORDS(MAX_PACKET_WORDS),.PACKET_SEQ_W(PACKET_SEQ_W)
    ) u_checker (
        .clk(clk),.rst(rst),.m_axis_tdata(m_axis_tdata),.m_axis_tvalid(m_axis_tvalid),
        .m_axis_tready(m_axis_tready),.m_axis_tlast(m_axis_tlast),.running_i(running_o),
        .packet_seq_i(packet_seq_o),.accepted_start_i(dut.accepted_start_event),
        .axis_fire_i(dut.axis_fire),.tail_fire_i(dut.tail_fire),
        .pattern_load_i(dut.pattern_load),.pattern_advance_i(dut.pattern_advance),
        .word_index_i(dut.word_index_q),
        .counter_state_i(dut.u_pattern_engine.counter_state),
        .prbs_state_i(dut.u_pattern_engine.prbs_state)
    );

    always @(posedge clk) begin
        clock_edges = clock_edges + 1;
        if (clock_edges > WATCHDOG_EDGES)
            $fatal(1,"%s watchdog expired",case_id);
        if (!rst) begin
            ready_signature = {ready_signature[30:0],m_axis_tready};
            if (m_axis_tvalid && !m_axis_tready)
                total_stalls = total_stalls + 1;
            if (m_axis_tvalid && m_axis_tready) begin
                total_fires = total_fires + 1;
                if (m_axis_tlast)
                    total_packets = total_packets + 1;
            end
        end
    end

    task automatic apply_reset;
        begin
            @(negedge clk);
            rst = 1'b1;
            cfg_commit_i = 1'b0;
            start_i = 1'b0;
            stop_i = 1'b0;
            m_axis_tready = 1'b0;
            repeat (2) @(posedge clk);
            #1;
            if (m_axis_tvalid || m_axis_tdata != 0 || m_axis_tlast || running_o || packet_seq_o != 0)
                $fatal(1,"%s reset state mismatch",case_id);
            @(negedge clk);
            rst = 1'b0;
        end
    endtask

    task automatic start_run(
        input logic [2:0] mode,
        input logic [31:0] fixed_value,
        input logic [31:0] counter_init,
        input logic [30:0] prbs_seed,
        input integer words,
        input logic continuous,
        input logic ready
    );
        begin
            @(negedge clk);
            mode_i = mode;
            fixed_value_i = fixed_value;
            counter_init_i = counter_init;
            prbs_seed_i = prbs_seed;
            packet_words_i = words[PACKET_WORDS_W-1:0];
            continuous_i = continuous;
            m_axis_tready = ready;
            config_version_i = config_version_i + 1'b1;
            cfg_commit_i = 1'b1;
            start_i = 1'b0;
            @(posedge clk);
            #1;
            if (!commit_accept_o || !config_apply_o || !active_config_valid_o)
                $fatal(1,"%s idle commit failed",case_id);
            @(negedge clk);
            cfg_commit_i = 1'b0;
            start_i = 1'b1;
            @(posedge clk);
            #1;
            if (!running_o || !m_axis_tvalid)
                $fatal(1,"%s accepted start failed",case_id);
            @(negedge clk);
            start_i = 1'b0;
        end
    endtask

    task automatic wait_fires(input integer target);
        begin
            while (total_fires < target) begin
                @(posedge clk);
                #1;
            end
        end
    endtask

    task automatic finish_case(input integer expected_fires,input integer expected_packets);
        integer fd;
        begin
            if (total_fires != expected_fires || total_packets != expected_packets)
                $fatal(1,"%s totals mismatch fires=%0d/%0d packets=%0d/%0d",
                       case_id,total_fires,expected_fires,total_packets,expected_packets);
            $display("M1C_CASE_STATS case=%s seed=%08h fires=%0d packets=%0d stalls=%0d ready_signature=%08h",
                     case_id,case_seed,total_fires,total_packets,total_stalls,ready_signature);
            $display("%s_PASS",case_id);
            fd = $fopen("m1c_test.pass","w");
            if (fd == 0) $fatal(1,"cannot create M1-C sentinel");
            $fdisplay(fd,"PASS case=%s",case_id);
            $fclose(fd);
            $finish;
        end
    endtask

    task automatic drive_periodic_until(input integer target,input integer high_cycles,input integer low_cycles);
        integer phase;
        begin
            phase = 0;
            while (total_fires < target) begin
                @(negedge clk);
                m_axis_tready = ((phase % (high_cycles+low_cycles)) < high_cycles);
                phase = phase + 1;
            end
        end
    endtask

    task automatic drive_random_until(input integer target,input reg [31:0] seed);
        reg [31:0] lfsr;
        begin
            lfsr = seed;
            while (total_fires < target) begin
                @(negedge clk);
                m_axis_tready = lfsr[0] | lfsr[5];
                lfsr = {lfsr[30:0],lfsr[31]^lfsr[21]^lfsr[1]^lfsr[0]};
            end
        end
    endtask

    task automatic run_tc01;
        begin
            apply_reset();
            start_run(M1_MODE_COUNTER,0,32'h1000_0000,31'h1,1,0,1);
            wait_fires(1);
            #1;
            if (running_o || m_axis_tvalid || packet_seq_o != 1)
                $fatal(1,"%s single length-one completion mismatch",case_id);
            finish_case(1,1);
        end
    endtask

    task automatic run_tc02;
        begin
            apply_reset();
            start_run(M1_MODE_PRBS31,0,0,31'h1234_5678,2,0,1);
            wait_fires(2);
            finish_case(2,1);
        end
    endtask

    task automatic run_tc03;
        begin
            apply_reset();
            start_run(M1_MODE_COUNTER,0,32'h4000_0000,31'h1,4096,0,1);
            wait_fires(4096);
            finish_case(4096,1);
        end
    endtask

    task automatic run_tc04;
        integer prior;
        begin
            apply_reset();
            start_run(M1_MODE_COUNTER,0,32'h0100_0000,31'h1,4,1,1);
            prior = total_fires;
            while (total_fires < 16) begin
                @(posedge clk); #1;
                if (total_fires != prior + 1)
                    $fatal(1,"%s continuous boundary bubble",case_id);
                prior = total_fires;
            end
            finish_case(16,4);
        end
    endtask

    task automatic run_tc05;
        begin
            apply_reset();
            start_run(M1_MODE_PRBS31,0,0,31'h2468_ACE1,5,1,0);
            drive_periodic_until(15,3,2);
            wait_fires(15);
            if (total_stalls == 0) $fatal(1,"%s produced no stall",case_id);
            finish_case(15,3);
        end
    endtask

    task automatic run_tc06;
        begin
            apply_reset();
            start_run(M1_MODE_IMPULSE,32'h7FFF_0001,0,31'h1,4,1,1);
            wait_fires(12);
            finish_case(12,3);
        end
    endtask

    task automatic run_tc07;
        begin
            apply_reset();
            start_run(M1_MODE_FIXED,32'hC0DE_C0DE,0,31'h1,7,0,0);
            drive_random_until(7,case_seed);
            wait_fires(7);
            if (total_stalls == 0) $fatal(1,"%s random case produced no stalls",case_id);
            finish_case(7,1);
        end
    endtask

    task automatic run_tc08;
        integer i;
        logic [31:0] held_data;
        begin
            apply_reset();
            start_run(M1_MODE_COUNTER,0,32'h8000_1000,31'h1,4,1,1);
            wait_fires(3);
            @(negedge clk); m_axis_tready = 1'b0;
            held_data = m_axis_tdata;
            for (i=0;i<128;i=i+1) begin
                @(posedge clk); #1;
                if (!m_axis_tvalid || !m_axis_tlast || m_axis_tdata !== held_data ||
                    packet_seq_o != 0 || total_packets != 0)
                    $fatal(1,"%s stalled tail changed/completed at edge %0d",case_id,i);
            end
            @(negedge clk); m_axis_tready = 1'b1;
            wait_fires(8);
            finish_case(8,2);
        end
    endtask

    task automatic run_tc09;
        begin
            apply_reset();
            start_run(M1_MODE_COUNTER,0,32'h9000_0000,31'h1,8,0,1);
            wait_fires(3);
            apply_reset();
            start_run(M1_MODE_COUNTER,0,32'hA000_0000,31'h1,8,0,1);
            wait_fires(11);
            finish_case(11,1);
        end
    endtask

    task automatic run_tc10;
        integer i;
        begin
            apply_reset();
            start_run(M1_MODE_PRBS31,0,0,31'h1111_1111,2,1,1);
            wait_fires(1);
            @(negedge clk); m_axis_tready = 1'b0;
            for (i=0;i<16;i=i+1) begin
                @(posedge clk); #1;
                if (!m_axis_tlast || packet_seq_o != 0)
                    $fatal(1,"%s reset-tail setup failed",case_id);
            end
            apply_reset();
            start_run(M1_MODE_PRBS31,0,0,31'h2222_2222,2,0,1);
            wait_fires(3);
            finish_case(3,1);
        end
    endtask

    initial begin
        total_fires = 0;
        total_packets = 0;
        total_stalls = 0;
        clock_edges = 0;
        ready_signature = 0;
        case_seed = 32'h6D2B79F5;
        if (!$value$plusargs("M1_CASE=%s",case_id)) $fatal(1,"M1_CASE required");
        if (!$value$plusargs("M1_SEED=%h",case_seed)) case_seed = 32'h6D2B79F5;
        case (case_id)
            "M1C_TC01_LEN1_SINGLE": run_tc01();
            "M1C_TC02_LEN2_SINGLE_PRBS": run_tc02();
            "M1C_TC03_MAX4096_SINGLE": run_tc03();
            "M1C_TC04_CONT_COUNTER_NO_BUBBLE": run_tc04();
            "M1C_TC05_CONT_PRBS_PERIODIC_BP": run_tc05();
            "M1C_TC06_CONT_IMPULSE_RESET": run_tc06();
            "M1C_TC07_FIXED_RANDOM_BP": run_tc07();
            "M1C_TC08_STALLED_TAIL": run_tc08();
            "M1C_TC09_RESET_MID_PACKET": run_tc09();
            "M1C_TC10_RESET_STALLED_TAIL": run_tc10();
            default: $fatal(1,"unknown M1-C case %s",case_id);
        endcase
    end
endmodule
