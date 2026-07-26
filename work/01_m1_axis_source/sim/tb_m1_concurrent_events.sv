`timescale 1ns/1ps
module tb_m1_concurrent_events;
 import m1_axis_source_pkg::*;localparam integer PW_W=$clog2(4097);
 logic clk=0,rst=1,cfg_commit_i=0,start_i=0,stop_i=0,error_clear_i=0;logic[2:0]shadow_mode_i=0;
 logic[31:0]shadow_fixed_value_i=0,shadow_counter_init_i=0;logic[30:0]shadow_prbs_seed_i=31'h12345678;logic[PW_W-1:0]shadow_packet_words_i=4;logic shadow_continuous_i=0;logic[31:0]shadow_config_version_i=0,m_axis_tdata;logic m_axis_tvalid,m_axis_tready=0,m_axis_tlast;
 logic commit_accept_o,config_apply_o,commit_conflict_o,pending_valid_o,active_config_valid_o,busy_o,idle_o,stop_pending_o;logic[31:0]active_config_version_o,packet_seq_o,error_count_o;logic[63:0]total_transfer_count_o;logic[PW_W-1:0]last_completed_words_o;logic[M1_ERROR_BITS-1:0]sticky_error_o;logic[7:0]last_error_code_o;
 string case_id;integer fires=0,packets=0,edges=0,fd;always #5 clk=~clk;m1_top dut(.*);
 always@(posedge clk)begin edges=edges+1;if(edges>2000)$fatal(1,"watchdog");if(!rst&&m_axis_tvalid&&m_axis_tready)begin fires=fires+1;if(m_axis_tlast)packets=packets+1;end end
 task automatic reset_dut;begin @(negedge clk);rst=1;cfg_commit_i=0;start_i=0;stop_i=0;error_clear_i=0;m_axis_tready=0;repeat(2)@(posedge clk);@(negedge clk);rst=0;end endtask
 task automatic shadow(input logic[2:0]m,input logic[31:0]f,input logic[31:0]c,input logic[30:0]s,input integer w,input logic cont,input logic[31:0]v);begin shadow_mode_i=m;shadow_fixed_value_i=f;shadow_counter_init_i=c;shadow_prbs_seed_i=s;shadow_packet_words_i=w[PW_W-1:0];shadow_continuous_i=cont;shadow_config_version_i=v;end endtask
 task automatic commit;begin @(negedge clk);cfg_commit_i=1;@(posedge clk);#1;@(negedge clk);cfg_commit_i=0;end endtask
 task automatic start(input logic ready);begin @(negedge clk);m_axis_tready=ready;start_i=1;@(posedge clk);#1;@(negedge clk);start_i=0;end endtask
 task automatic wait_count(input integer target);begin while(fires<target)begin@(posedge clk);#1;end end endtask
 task automatic done;begin $display("M1F_CONC_STATS case=%s fires=%0d packets=%0d errors=%0d sticky=%03h code=%02h version=%08h",case_id,fires,packets,error_count_o,sticky_error_o,last_error_code_o,active_config_version_o);$display("%s_PASS",case_id);fd=$fopen("m1f_concurrent.pass","w");$fdisplay(fd,"PASS");$fclose(fd);$finish;end endtask
 initial begin if(!$value$plusargs("M1_CASE=%s",case_id))$fatal(1,"case required");reset_dut();
  case(case_id)
   "M1F_CONC01_IDLE_ARBITRATION":begin
     @(negedge clk);start_i=1;stop_i=1;@(posedge clk);#1;if(!idle_o||error_count_o!=1||last_error_code_o!=ERR_STOP_ILLEGAL)$fatal(1,"start stop idle");@(negedge clk);start_i=0;stop_i=0;error_clear_i=1;@(posedge clk);#1;
     @(negedge clk);error_clear_i=0;shadow(M1_MODE_COUNTER,0,32'h10,1,4,0,32'h11);cfg_commit_i=1;start_i=1;@(posedge clk);#1;if(!commit_accept_o||!config_apply_o||!idle_o||active_config_version_o!=32'h11||error_count_o!=0)$fatal(1,"start commit idle");done();end
   "M1F_CONC02_STOP_COMMIT_MID":begin
     shadow(M1_MODE_COUNTER,0,32'h20,1,4,1,1);commit();start(0);@(negedge clk);shadow(M1_MODE_FIXED,32'h55,0,1,3,1,2);stop_i=1;cfg_commit_i=1;@(posedge clk);#1;if(!pending_valid_o||!stop_pending_o||error_count_o!=0)$fatal(1,"mid capture");@(negedge clk);stop_i=0;cfg_commit_i=0;m_axis_tready=1;wait_count(4);if(!idle_o||active_config_version_o!=2||packet_seq_o!=1)$fatal(1,"mid completion");done();end
   "M1F_CONC03_TAIL_MATRIX":begin
     shadow(M1_MODE_COUNTER,0,32'h30,1,2,1,1);commit();start(1);wait_count(1);@(negedge clk);stop_i=1;@(posedge clk);#1;if(!idle_o||packet_seq_o!=1)$fatal(1,"stop tail");
     @(negedge clk);stop_i=0;shadow(M1_MODE_COUNTER,0,32'h40,1,2,1,2);cfg_commit_i=1;@(posedge clk);#1;@(negedge clk);cfg_commit_i=0;start_i=1;@(posedge clk);#1;@(negedge clk);start_i=0;wait_count(3);shadow(M1_MODE_PRBS31,0,0,31'h12345678,3,1,3);cfg_commit_i=1;@(posedge clk);#1;if(!config_apply_o||active_config_version_o!=3||!busy_o||m_axis_tdata!={1'b0,31'h12345678})$fatal(1,"commit tail");
     @(negedge clk);cfg_commit_i=0;stop_i=1;shadow(M1_MODE_FIXED,32'h77,0,1,1,1,4);cfg_commit_i=1;while(!m_axis_tlast)begin@(posedge clk);#1;end @(posedge clk);#1;if(!idle_o||active_config_version_o!=4)$fatal(1,"stop commit tail");done();end
   "M1F_CONC04_CLEAR_MATRIX":begin
     @(negedge clk);stop_i=1;@(posedge clk);#1;@(negedge clk);error_clear_i=1;@(posedge clk);#1;if(error_count_o!=1||sticky_error_o!=(1<<ERR_STOP_ILLEGAL_BIT))$fatal(1,"clear single");
     @(negedge clk);stop_i=0;error_clear_i=0;shadow(M1_MODE_FIXED,32'h88,0,1,4,0,1);cfg_commit_i=1;@(posedge clk);#1;@(negedge clk);cfg_commit_i=0;start_i=1;@(posedge clk);#1;@(negedge clk);start_i=1;stop_i=1;error_clear_i=1;@(posedge clk);#1;if(error_count_o!=1||!sticky_error_o[ERR_START_BUSY_BIT]||!sticky_error_o[ERR_STOP_ILLEGAL_BIT]||last_error_code_o!=ERR_START_BUSY)$fatal(1,"clear multi");done();end
   "M1F_CONC05_RESET_PRIORITY":begin
     @(negedge clk);rst=1;cfg_commit_i=1;start_i=1;stop_i=1;error_clear_i=1;m_axis_tready=1;@(posedge clk);#1;if(!idle_o||active_config_valid_o||error_count_o!=0||packet_seq_o!=0||commit_accept_o)$fatal(1,"reset commands");
     @(negedge clk);rst=0;cfg_commit_i=0;start_i=0;stop_i=0;error_clear_i=0;shadow(M1_MODE_COUNTER,0,32'h50,1,4,1,5);cfg_commit_i=1;@(posedge clk);#1;@(negedge clk);cfg_commit_i=0;start_i=1;m_axis_tready=0;@(posedge clk);#1;if(!m_axis_tvalid||m_axis_tlast)$fatal(1,"stalled valid setup");@(negedge clk);rst=1;cfg_commit_i=1;start_i=1;stop_i=1;@(posedge clk);#1;if(m_axis_tvalid||packet_seq_o!=0||active_config_valid_o)$fatal(1,"reset stalled valid");
     @(negedge clk);rst=0;cfg_commit_i=0;start_i=0;stop_i=0;shadow(M1_MODE_FIXED,32'h51,0,1,1,1,6);cfg_commit_i=1;@(posedge clk);#1;@(negedge clk);cfg_commit_i=0;start_i=1;@(posedge clk);#1;if(!m_axis_tlast)$fatal(1,"stalled tail setup");@(negedge clk);rst=1;@(posedge clk);#1;if(packet_seq_o!=0||m_axis_tvalid)$fatal(1,"reset stalled tail");done();end
   "M1F_CONC06_PENDING_TAIL_MATRIX":begin
     shadow(M1_MODE_COUNTER,0,32'h60,1,2,1,1);commit();start(0);shadow(M1_MODE_FIXED,32'h61,0,1,2,1,2);commit();@(negedge clk);m_axis_tready=1;wait_count(1);shadow(M1_MODE_FIXED,32'h62,0,1,2,1,3);cfg_commit_i=1;@(posedge clk);#1;if(!config_apply_o||!commit_conflict_o||active_config_version_o!=2)$fatal(1,"pending new");
     @(negedge clk);cfg_commit_i=0;shadow(M1_MODE_FIXED,32'h63,0,1,2,1,4);cfg_commit_i=1;@(posedge clk);#1;@(negedge clk);cfg_commit_i=0;stop_i=1;while(!m_axis_tlast)begin@(posedge clk);#1;end @(posedge clk);#1;if(!idle_o||active_config_version_o!=4)$fatal(1,"pending stop");
     @(negedge clk);stop_i=0;start_i=1;m_axis_tready=0;@(posedge clk);#1;@(negedge clk);start_i=0;shadow(M1_MODE_FIXED,32'h65,0,1,2,1,5);cfg_commit_i=1;@(posedge clk);#1;@(negedge clk);cfg_commit_i=0;m_axis_tready=1;wait_count(fires+1);shadow(M1_MODE_FIXED,32'h66,0,1,2,1,6);cfg_commit_i=1;stop_i=1;@(posedge clk);#1;if(!idle_o||active_config_version_o!=5||!commit_conflict_o)$fatal(1,"pending stop new");done();end
   "M1F_CONC07_ATOMIC_SWITCHES":begin
     shadow(M1_MODE_COUNTER,0,32'h70,1,2,1,1);commit();start(0);shadow(M1_MODE_PRBS31,0,0,31'h12345678,3,1,2);commit();@(negedge clk);m_axis_tready=1;wait_count(2);if(active_config_version_o!=2||m_axis_tdata!={1'b0,31'h12345678}||m_axis_tlast)$fatal(1,"atomic prbs");
     shadow(M1_MODE_FIXED,32'h71717171,0,1,1,0,3);commit();wait_count(5);if(!idle_o||active_config_version_o!=3)$fatal(1,"atomic continuous");start(1);wait_count(6);if(!idle_o||last_completed_words_o!=1)$fatal(1,"atomic pw");done();end
   default:$fatal(1,"unknown concurrency case");
  endcase
 end
endmodule
