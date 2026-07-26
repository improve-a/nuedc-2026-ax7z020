`timescale 1ns/1ps
module tb_m1_top_errors;
 import m1_axis_source_pkg::*;
 localparam integer PW_W=$clog2(4097);
 logic clk=0,rst=1,cfg_commit_i=0,start_i=0,stop_i=0,error_clear_i=0;
 logic[2:0]shadow_mode_i=0;logic[31:0]shadow_fixed_value_i=0,shadow_counter_init_i=0;
 logic[30:0]shadow_prbs_seed_i=1;logic[PW_W-1:0]shadow_packet_words_i=1;logic shadow_continuous_i=0;
 logic[31:0]shadow_config_version_i=0,m_axis_tdata;logic m_axis_tvalid,m_axis_tready=0,m_axis_tlast;
 logic commit_accept_o,config_apply_o,commit_conflict_o,pending_valid_o,active_config_valid_o,busy_o,idle_o,stop_pending_o;
 logic[31:0]active_config_version_o,packet_seq_o,error_count_o;logic[63:0]total_transfer_count_o;
 logic[PW_W-1:0]last_completed_words_o;logic[M1_ERROR_BITS-1:0]sticky_error_o;logic[7:0]last_error_code_o;
 string case_id;integer fires,packets,fd,edges;
 always #5 clk=~clk;
 m1_top dut(.*);
 always@(posedge clk)begin edges=edges+1;if(edges>5000)$fatal(1,"watchdog");if(!rst&&m_axis_tvalid&&m_axis_tready)begin fires=fires+1;if(m_axis_tlast)packets=packets+1;end end
 task automatic reset_dut;begin @(negedge clk);rst=1;cfg_commit_i=0;start_i=0;stop_i=0;error_clear_i=0;m_axis_tready=0;repeat(2)@(posedge clk);@(negedge clk);rst=0;end endtask
 task automatic set_shadow(input logic[2:0]m,input logic[31:0]f,input logic[31:0]c,input logic[30:0]s,input integer w,input logic cont,input logic[31:0]v);begin shadow_mode_i=m;shadow_fixed_value_i=f;shadow_counter_init_i=c;shadow_prbs_seed_i=s;shadow_packet_words_i=w[PW_W-1:0];shadow_continuous_i=cont;shadow_config_version_i=v;end endtask
 task automatic pulse_commit;begin @(negedge clk);cfg_commit_i=1;@(posedge clk);#1;@(negedge clk);cfg_commit_i=0;end endtask
 task automatic start_run(input logic ready);begin @(negedge clk);m_axis_tready=ready;start_i=1;@(posedge clk);#1;@(negedge clk);start_i=0;end endtask
 task automatic wait_fires(input integer n);begin while(fires<n)begin@(posedge clk);#1;end end endtask
 task automatic done;begin $display("M1E_CASE_STATS case=%s fires=%0d packets=%0d error_count=%0d sticky=%03h code=%02h active_version=%08h",case_id,fires,packets,error_count_o,sticky_error_o,last_error_code_o,active_config_version_o);$display("%s_PASS",case_id);fd=$fopen("m1e_test.pass","w");$fdisplay(fd,"PASS");$fclose(fd);$finish;end endtask
 initial begin fires=0;packets=0;edges=0;if(!$value$plusargs("M1_CASE=%s",case_id))$fatal(1,"case required");reset_dut();
  case(case_id)
   "M1E_TC01_INVALID_MODE":begin set_shadow(7,0,0,1,4,0,1);pulse_commit();if(active_config_valid_o||!sticky_error_o[ERR_CFG_MODE_BIT]||error_count_o!=1||last_error_code_o!=ERR_CFG_MODE)$fatal(1,"mode");done();end
   "M1E_TC02_PACKET_LENGTH_ERRORS":begin set_shadow(M1_MODE_COUNTER,0,0,1,0,0,1);pulse_commit();set_shadow(M1_MODE_COUNTER,0,0,1,4097,0,2);pulse_commit();if(!sticky_error_o[ERR_CFG_PACKET_ZERO_BIT]||!sticky_error_o[ERR_CFG_PACKET_RANGE_BIT]||error_count_o!=2||last_error_code_o!=ERR_CFG_PACKET_RANGE)$fatal(1,"length");done();end
   "M1E_TC03_PRBS_ZERO":begin set_shadow(M1_MODE_PRBS31,0,0,0,4,0,1);pulse_commit();if(!sticky_error_o[ERR_CFG_PRBS_ZERO_BIT]||error_count_o!=1||last_error_code_o!=ERR_CFG_PRBS_ZERO)$fatal(1,"prbs");done();end
   "M1E_TC04_START_ERRORS":begin @(negedge clk);start_i=1;@(posedge clk);#1;@(negedge clk);start_i=0;set_shadow(M1_MODE_COUNTER,0,32'h1000,1,4,0,4);pulse_commit();start_run(0);@(negedge clk);start_i=1;@(posedge clk);#1;if(!sticky_error_o[ERR_START_NO_ACTIVE_BIT]||!sticky_error_o[ERR_START_BUSY_BIT]||error_count_o!=2||last_error_code_o!=ERR_START_BUSY||m_axis_tdata!=32'h1000)$fatal(1,"start errors");done();end
   "M1E_TC05_STOP_ERRORS":begin @(negedge clk);stop_i=1;@(posedge clk);#1;@(negedge clk);stop_i=0;set_shadow(M1_MODE_FIXED,32'h55,0,1,4,0,5);pulse_commit();start_run(0);@(negedge clk);stop_i=1;@(posedge clk);#1;if(!sticky_error_o[ERR_STOP_ILLEGAL_BIT]||error_count_o!=2||!busy_o)$fatal(1,"stop errors");done();end
   "M1E_TC06_COMMIT_CONFLICT":begin set_shadow(M1_MODE_COUNTER,0,0,1,4,1,6);pulse_commit();start_run(0);set_shadow(M1_MODE_FIXED,32'h61,0,1,2,1,32'h61);pulse_commit();set_shadow(M1_MODE_FIXED,32'h62,0,1,3,1,32'h62);pulse_commit();if(!sticky_error_o[ERR_COMMIT_CONFLICT_BIT]||error_count_o!=1||!pending_valid_o||active_config_version_o!=6)$fatal(1,"conflict");done();end
   "M1E_TC07_MULTI_REAL_CLEAR":begin set_shadow(M1_MODE_COUNTER,0,0,1,4,0,7);pulse_commit();start_run(0);@(negedge clk);start_i=1;stop_i=1;@(posedge clk);#1;if(!sticky_error_o[ERR_START_BUSY_BIT]||!sticky_error_o[ERR_STOP_ILLEGAL_BIT]||error_count_o!=1||last_error_code_o!=ERR_START_BUSY)$fatal(1,"multi");@(negedge clk);error_clear_i=1;@(posedge clk);#1;if(error_count_o!=1||last_error_code_o!=ERR_START_BUSY||$countones(sticky_error_o)!=2)$fatal(1,"clear multi");done();end
   "M1E_TC08_INVALID_PRESERVES_STREAM":begin set_shadow(M1_MODE_COUNTER,0,32'h8000,1,8,1,8);pulse_commit();start_run(1);wait_fires(2);@(negedge clk);set_shadow(7,0,0,1,4,1,32'h88);cfg_commit_i=1;@(posedge clk);#1;if(commit_accept_o||config_apply_o||pending_valid_o||active_config_version_o!=8||m_axis_tdata!=32'h8003||!sticky_error_o[ERR_CFG_MODE_BIT])$fatal(1,"preserve");done();end
   default:$fatal(1,"unknown integrated case");
  endcase
 end
endmodule
