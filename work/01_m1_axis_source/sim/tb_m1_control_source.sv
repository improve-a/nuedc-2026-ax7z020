`timescale 1ns/1ps

module tb_m1_control_source;
    import m1_axis_source_pkg::*;
    localparam integer DATA_W=32, PRBS_W=31, MAX_PACKET_WORDS=4096;
    localparam integer PACKET_WORDS_W=$clog2(MAX_PACKET_WORDS+1);

    logic clk=0, rst=1, cfg_commit_i=0, start_i=0, stop_i=0;
    logic [2:0] mode_i=M1_MODE_COUNTER;
    logic [31:0] fixed_value_i=0, counter_init_i=0;
    logic [30:0] prbs_seed_i=1;
    logic [PACKET_WORDS_W-1:0] packet_words_i=1;
    logic continuous_i=0;
    logic [31:0] config_version_i=0;
    logic [31:0] m_axis_tdata;
    logic m_axis_tvalid, m_axis_tready=0, m_axis_tlast;
    logic commit_accept_o,config_apply_o,commit_conflict_o,pending_valid_o;
    logic active_config_valid_o,busy_o,idle_o,stop_pending_o;
    logic [31:0] active_config_version_o,packet_seq_o;
    logic [63:0] total_transfer_count_o;
    logic [PACKET_WORDS_W-1:0] last_completed_words_o;
    integer fires,packets,stalls,edges;
    string case_id;

    always #5 clk=~clk;

    m1_packet_source dut(
        .clk(clk),.rst(rst),.cfg_commit_i(cfg_commit_i),.start_i(start_i),.stop_i(stop_i),
        .mode_i(mode_i),.fixed_value_i(fixed_value_i),.counter_init_i(counter_init_i),
        .prbs_seed_i(prbs_seed_i),.packet_words_i(packet_words_i),.continuous_i(continuous_i),
        .config_version_i(config_version_i),.m_axis_tdata(m_axis_tdata),.m_axis_tvalid(m_axis_tvalid),
        .m_axis_tready(m_axis_tready),.m_axis_tlast(m_axis_tlast),.commit_accept_o(commit_accept_o),
        .config_apply_o(config_apply_o),.commit_conflict_o(commit_conflict_o),
        .pending_valid_o(pending_valid_o),.active_config_valid_o(active_config_valid_o),
        .active_config_version_o(active_config_version_o),.busy_o(busy_o),.idle_o(idle_o),
        .stop_pending_o(stop_pending_o),.packet_seq_o(packet_seq_o),
        .total_transfer_count_o(total_transfer_count_o),.last_completed_words_o(last_completed_words_o)
    );

    m1c_packet_checker u_checker(
        .clk(clk),.rst(rst),.m_axis_tdata(m_axis_tdata),.m_axis_tvalid(m_axis_tvalid),
        .m_axis_tready(m_axis_tready),.m_axis_tlast(m_axis_tlast),.running_i(busy_o),
        .packet_seq_i(packet_seq_o),.accepted_start_i(dut.accepted_start_event),
        .axis_fire_i(dut.axis_fire),.tail_fire_i(dut.tail_fire),.pattern_load_i(dut.pattern_load),
        .pattern_advance_i(dut.pattern_advance),.word_index_i(dut.word_index_q),
        .counter_state_i(dut.u_pattern_engine.counter_state),.prbs_state_i(dut.u_pattern_engine.prbs_state)
    );

    always @(posedge clk) begin
        edges=edges+1;
        if(edges>20000)$fatal(1,"%s watchdog",case_id);
        if(!rst) begin
            if(m_axis_tvalid&&!m_axis_tready) stalls=stalls+1;
            if(m_axis_tvalid&&m_axis_tready) begin
                fires=fires+1;
                if(m_axis_tlast) packets=packets+1;
            end
        end
    end

    task automatic apply_reset;
        begin
            @(negedge clk); rst=1; cfg_commit_i=0; start_i=0; stop_i=0; m_axis_tready=0;
            repeat(2)@(posedge clk); #1;
            if(!idle_o||busy_o||m_axis_tvalid||active_config_valid_o||pending_valid_o||
               stop_pending_o||packet_seq_o!=0||active_config_version_o!=0)$fatal(1,"%s reset mismatch",case_id);
            @(negedge clk); rst=0;
        end
    endtask

    task automatic set_shadow(input logic[2:0] mode,input logic[31:0] fixed_value,
        input logic[31:0] counter_init,input logic[30:0] seed,input integer words,
        input logic continuous,input logic[31:0] version);
        begin
            mode_i=mode; fixed_value_i=fixed_value; counter_init_i=counter_init;
            prbs_seed_i=seed; packet_words_i=words[PACKET_WORDS_W-1:0];
            continuous_i=continuous; config_version_i=version;
        end
    endtask

    task automatic commit_at_idle(input logic expect_valid);
        begin
            @(negedge clk); cfg_commit_i=1;
            @(posedge clk); #1;
            if(expect_valid) begin
                if(!commit_accept_o||!config_apply_o||commit_conflict_o||!active_config_valid_o)
                    $fatal(1,"%s valid idle commit result mismatch",case_id);
            end else if(commit_accept_o||config_apply_o||commit_conflict_o)
                $fatal(1,"%s invalid idle commit was accepted",case_id);
            @(negedge clk); cfg_commit_i=0;
        end
    endtask

    task automatic start_run(input logic ready);
        begin
            @(negedge clk); m_axis_tready=ready; start_i=1;
            @(posedge clk); #1;
            if(!busy_o||!m_axis_tvalid)$fatal(1,"%s start not accepted",case_id);
            @(negedge clk); start_i=0;
        end
    endtask

    task automatic wait_fires(input integer target);
        begin while(fires<target)begin @(posedge clk);#1;end end
    endtask

    task automatic finish_case;
        integer fd;
        begin
            $display("M1D_CASE_STATS case=%s fires=%0d packets=%0d stalls=%0d active_version=%08h",
                     case_id,fires,packets,stalls,active_config_version_o);
            $display("%s_PASS",case_id);
            fd=$fopen("m1d_test.pass","w"); if(fd==0)$fatal(1,"sentinel create failed");
            $fdisplay(fd,"PASS case=%s",case_id);$fclose(fd);$finish;
        end
    endtask

    task automatic run_tc01;
        begin
            apply_reset(); @(negedge clk); set_shadow(M1_MODE_COUNTER,0,32'h1100,1,4,0,32'h11);
            cfg_commit_i=1;start_i=1;m_axis_tready=1;
            @(posedge clk);#1;
            if(!commit_accept_o||!config_apply_o||busy_o||active_config_version_o!=32'h11)
                $fatal(1,"%s commit+start arbitration failed",case_id);
            @(negedge clk);cfg_commit_i=0;start_i=0;
            start_run(1);wait_fires(4);
            if(!idle_o||packet_seq_o!=1)$fatal(1,"%s single completion failed",case_id);
            finish_case();
        end
    endtask

    task automatic run_tc02;
        begin
            apply_reset();set_shadow(M1_MODE_COUNTER,0,32'h2100,1,4,1,32'h21);commit_at_idle(1);start_run(1);wait_fires(2);
            @(negedge clk);set_shadow(M1_MODE_FIXED,32'hA5A5_2200,0,1,3,1,32'h22);cfg_commit_i=1;
            @(posedge clk);#1;if(!commit_accept_o||config_apply_o||!pending_valid_o)$fatal(1,"%s pending capture failed",case_id);
            @(negedge clk);cfg_commit_i=0;set_shadow(M1_MODE_IMPULSE,32'hDEAD_BEEF,0,1,7,1,32'h23);
            wait_fires(4);#1;
            if(active_config_version_o!=32'h22||pending_valid_o||!config_apply_o||m_axis_tdata!=32'hA5A5_2200)
                $fatal(1,"%s pending apply/shadow isolation failed",case_id);
            wait_fires(7);finish_case();
        end
    endtask

    task automatic run_tc03;
        begin
            apply_reset();set_shadow(M1_MODE_COUNTER,0,32'h3100,1,4,1,32'h31);commit_at_idle(1);start_run(1);wait_fires(3);
            @(negedge clk);m_axis_tready=0;set_shadow(M1_MODE_FIXED,32'h3232_3232,0,1,2,1,32'h32);cfg_commit_i=1;
            @(posedge clk);#1;if(!pending_valid_o||config_apply_o||packet_seq_o!=0)$fatal(1,"%s stalled pending failed",case_id);
            @(negedge clk);set_shadow(M1_MODE_FIXED,32'h3333_3333,0,1,3,1,32'h33);
            @(posedge clk);#1;if(!commit_conflict_o||active_config_version_o!=32'h31||packet_seq_o!=0)$fatal(1,"%s stalled conflict failed",case_id);
            @(negedge clk);cfg_commit_i=0;m_axis_tready=1;
            @(posedge clk);#1;if(active_config_version_o!=32'h32||pending_valid_o||packet_seq_o!=1||m_axis_tdata!=32'h3232_3232)
                $fatal(1,"%s stalled tail apply failed",case_id);
            finish_case();
        end
    endtask

    task automatic run_tc04;
        begin
            apply_reset();set_shadow(M1_MODE_COUNTER,0,32'h4100,1,4,1,32'h41);commit_at_idle(1);start_run(1);wait_fires(3);
            @(negedge clk);set_shadow(M1_MODE_PRBS31,0,0,31'h1234_5678,2,1,32'h42);cfg_commit_i=1;
            @(posedge clk);#1;
            if(!commit_accept_o||!config_apply_o||active_config_version_o!=32'h42||m_axis_tdata!=32'h1234_5678||m_axis_tlast)
                $fatal(1,"%s direct tail apply failed",case_id);
            @(negedge clk);cfg_commit_i=0;wait_fires(6);finish_case();
        end
    endtask

    task automatic run_tc05;
        begin
            apply_reset();set_shadow(M1_MODE_COUNTER,0,32'h5000,1,4,1,32'h50);commit_at_idle(1);start_run(1);wait_fires(1);
            @(negedge clk);set_shadow(M1_MODE_FIXED,32'h5151_5151,0,1,2,1,32'h51);cfg_commit_i=1;
            @(posedge clk);#1;if(!pending_valid_o)$fatal(1,"%s old pending missing",case_id);
            @(negedge clk);cfg_commit_i=0;wait_fires(3);
            @(negedge clk);set_shadow(M1_MODE_IMPULSE,32'h5252_5252,0,1,3,1,32'h52);cfg_commit_i=1;
            @(posedge clk);#1;
            if(!commit_conflict_o||!config_apply_o||active_config_version_o!=32'h51||m_axis_tdata!=32'h5151_5151)
                $fatal(1,"%s pending/new tail ordering failed",case_id);
            finish_case();
        end
    endtask

    task automatic run_tc06;
        begin
            apply_reset();set_shadow(M1_MODE_COUNTER,0,32'h6100,1,4,1,32'h61);commit_at_idle(1);start_run(1);wait_fires(1);
            @(negedge clk);set_shadow(M1_MODE_FIXED,32'h6262_6262,0,1,2,1,32'h62);cfg_commit_i=1;stop_i=1;
            @(posedge clk);#1;if(!commit_accept_o||!pending_valid_o||!stop_pending_o)$fatal(1,"%s stop+commit capture failed",case_id);
            @(negedge clk);cfg_commit_i=0;stop_i=0;wait_fires(4);#1;
            if(!idle_o||pending_valid_o||stop_pending_o||active_config_version_o!=32'h62)$fatal(1,"%s stop boundary failed",case_id);
            start_run(1);if(m_axis_tdata!=32'h6262_6262)$fatal(1,"%s restart did not use applied config",case_id);
            finish_case();
        end
    endtask

    task automatic run_tc07;
        begin
            apply_reset();set_shadow(M1_MODE_COUNTER,0,32'h7100,1,4,1,32'h71);commit_at_idle(1);start_run(1);wait_fires(3);
            @(negedge clk);set_shadow(M1_MODE_FIXED,32'h7272_7272,0,1,2,1,32'h72);cfg_commit_i=1;stop_i=1;
            @(posedge clk);#1;
            if(!commit_accept_o||!config_apply_o||!idle_o||active_config_version_o!=32'h72||packet_seq_o!=1)
                $fatal(1,"%s stop+commit+tail failed",case_id);
            finish_case();
        end
    endtask

    task automatic run_tc08;
        begin
            apply_reset();@(negedge clk);start_i=1;@(posedge clk);#1;if(busy_o)$fatal(1,"%s no-active start accepted",case_id);
            @(negedge clk);set_shadow(M1_MODE_COUNTER,0,32'h8100,1,4,0,32'h81);cfg_commit_i=1;
            @(posedge clk);#1;if(!config_apply_o||busy_o)$fatal(1,"%s commit phase failed",case_id);
            @(negedge clk);cfg_commit_i=0;stop_i=1;
            @(posedge clk);#1;if(busy_o)$fatal(1,"%s start+stop accepted",case_id);
            @(negedge clk);stop_i=0;start_i=0;start_run(1);wait_fires(1);
            @(negedge clk);m_axis_tready=0;start_i=1;
            @(posedge clk);#1;
            if(!busy_o||!m_axis_tvalid||m_axis_tdata!=32'h8101)
                $fatal(1,"%s busy start disturbed stalled sequence",case_id);
            finish_case();
        end
    endtask

    task automatic run_tc09;
        begin
            apply_reset();set_shadow(M1_MODE_COUNTER,0,32'h9100,1,2,1,32'h91);commit_at_idle(1);start_run(1);wait_fires(1);
            @(negedge clk);set_shadow(M1_MODE_FIXED,32'h9292_9292,0,1,2,0,32'h92);cfg_commit_i=1;
            @(posedge clk);#1;if(!idle_o||active_config_version_o!=32'h92)$fatal(1,"%s continuous to single failed",case_id);
            apply_reset();set_shadow(M1_MODE_COUNTER,0,32'h9300,1,2,0,32'h93);commit_at_idle(1);start_run(1);wait_fires(fires+1);
            @(negedge clk);set_shadow(M1_MODE_PRBS31,0,0,31'h1234_5678,2,1,32'h94);cfg_commit_i=1;
            @(posedge clk);#1;if(!idle_o||active_config_version_o!=32'h94)$fatal(1,"%s single to continuous auto-ran",case_id);
            @(negedge clk);cfg_commit_i=0;start_i=0;start_run(1);if(m_axis_tdata!=32'h1234_5678)$fatal(1,"%s new continuous start wrong",case_id);
            finish_case();
        end
    endtask

    task automatic run_tc10;
        begin
            apply_reset();set_shadow(M1_MODE_COUNTER,0,32'hA100,1,2,1,32'hA1);commit_at_idle(1);start_run(1);wait_fires(1);
            @(negedge clk);set_shadow(M1_MODE_PRBS31,0,0,31'h1234_5678,3,1,32'hA2);cfg_commit_i=1;
            @(posedge clk);#1;if(active_config_version_o!=32'hA2||m_axis_tdata!=32'h1234_5678||m_axis_tlast)$fatal(1,"%s PRBS switch failed",case_id);
            @(negedge clk);cfg_commit_i=0;wait_fires(4);
            @(negedge clk);set_shadow(M1_MODE_FIXED,32'hA3A3_A3A3,0,1,2,1,32'hA3);cfg_commit_i=1;
            @(posedge clk);#1;if(active_config_version_o!=32'hA3||m_axis_tdata!=32'hA3A3_A3A3)$fatal(1,"%s fixed switch failed",case_id);
            @(negedge clk);cfg_commit_i=0;wait_fires(6);
            @(negedge clk);set_shadow(M1_MODE_IMPULSE,32'hA4A4_A4A4,0,1,2,1,32'hA4);cfg_commit_i=1;
            @(posedge clk);#1;if(active_config_version_o!=32'hA4||m_axis_tdata!=32'hA4A4_A4A4)$fatal(1,"%s impulse switch failed",case_id);
            finish_case();
        end
    endtask

    task automatic run_tc11;
        integer i;
        begin
            apply_reset();set_shadow(M1_MODE_COUNTER,0,32'hB100,1,2,1,32'hB1);commit_at_idle(1);start_run(1);wait_fires(1);
            @(negedge clk);m_axis_tready=0;stop_i=1;@(posedge clk);#1;
            if(!stop_pending_o||packet_seq_o!=0||!busy_o)$fatal(1,"%s stalled stop setup failed",case_id);
            @(negedge clk);stop_i=0;
            for(i=0;i<64;i=i+1)begin @(posedge clk);#1;if(!stop_pending_o||packet_seq_o!=0||!m_axis_tlast)$fatal(1,"%s stalled stop changed",case_id);end
            @(negedge clk);m_axis_tready=1;@(posedge clk);#1;
            if(!idle_o||stop_pending_o||packet_seq_o!=1)$fatal(1,"%s stalled stop completion failed",case_id);
            finish_case();
        end
    endtask

    task automatic run_tc12;
        logic [31:0] held_version;
        begin
            apply_reset();set_shadow(M1_MODE_FIXED,32'hC100_C100,0,1,4,0,32'hC1);commit_at_idle(1);held_version=active_config_version_o;
            set_shadow(3'd7,0,0,1,4,0,32'hC2);commit_at_idle(0);if(active_config_version_o!=held_version)$fatal(1,"%s illegal mode changed active",case_id);
            set_shadow(M1_MODE_COUNTER,0,0,1,0,0,32'hC3);commit_at_idle(0);
            set_shadow(M1_MODE_COUNTER,0,0,1,4097,0,32'hC4);commit_at_idle(0);
            set_shadow(M1_MODE_PRBS31,0,0,0,4,0,32'hC5);commit_at_idle(0);
            set_shadow(M1_MODE_FIXED,32'hC100_C100,0,1,4,0,32'hC1);start_run(1);wait_fires(1);
            @(negedge clk);set_shadow(M1_MODE_PRBS31,0,0,0,4,1,32'hC6);cfg_commit_i=1;
            @(posedge clk);#1;if(commit_accept_o||config_apply_o||pending_valid_o||active_config_version_o!=held_version)$fatal(1,"%s busy invalid commit changed state",case_id);
            finish_case();
        end
    endtask

    initial begin
        fires=0;packets=0;stalls=0;edges=0;
        if(!$value$plusargs("M1_CASE=%s",case_id))$fatal(1,"M1_CASE required");
        case(case_id)
            "M1D_TC01_IDLE_COMMIT_START":run_tc01();
            "M1D_TC02_PENDING_APPLY_SHADOW_ISOLATION":run_tc02();
            "M1D_TC03_STALLED_TAIL_PENDING_CONFLICT":run_tc03();
            "M1D_TC04_DIRECT_TAIL_COMMIT":run_tc04();
            "M1D_TC05_PENDING_TAIL_NEW_COMMIT":run_tc05();
            "M1D_TC06_STOP_MID_WITH_COMMIT":run_tc06();
            "M1D_TC07_STOP_COMMIT_TAIL":run_tc07();
            "M1D_TC08_START_ARBITRATION":run_tc08();
            "M1D_TC09_CONTINUOUS_TRANSITIONS":run_tc09();
            "M1D_TC10_PATTERN_VERSION_SWITCHES":run_tc10();
            "M1D_TC11_STOP_STALLED_TAIL":run_tc11();
            "M1D_TC12_INVALID_COMMIT_NO_CHANGE":run_tc12();
            default:$fatal(1,"unknown M1-D case %s",case_id);
        endcase
    end
endmodule
