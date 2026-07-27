`timescale 1ns/1ps
module tb_m1_checker_negative;
 logic clk=0,rst=1,tvalid=0,tready=0,tlast=0,stream_end_i=0;logic[31:0]tdata=0;logic[15:0]packet_words_i=4;logic[31:0]counter_init_i=32'h100;logic[7:0]detected_o;string case_id;integer fd;
 always #5 clk=~clk;m1_axis_protocol_checker dut(.*);
 task automatic drive_edge(input logic v,input logic r,input logic[31:0]d,input logic l,input logic e);begin @(negedge clk);tvalid=v;tready=r;tdata=d;tlast=l;stream_end_i=e;@(posedge clk);#1;end endtask
 task automatic pass_if(input integer bit_no);begin if(!detected_o[bit_no])$fatal(1,"checker failed to classify expected fault bit=%0d detected=%02h",bit_no,detected_o);$display("M1F_CHECKER_DETECTED case=%s bit=%0d detected=%02h",case_id,bit_no,detected_o);$display("%s_PASS",case_id);fd=$fopen("m1f_checker.pass","w");$fdisplay(fd,"PASS");$fclose(fd);$finish;end endtask
 initial begin if(!$value$plusargs("M1_CASE=%s",case_id))$fatal(1,"case required");repeat(2)@(posedge clk);@(negedge clk);rst=0;
  case(case_id)
   "M1F_CHK01_STALL_DATA":begin drive_edge(1,0,32'h100,0,0);drive_edge(1,0,32'h101,0,0);pass_if(0);end
   "M1F_CHK02_STALL_LAST":begin drive_edge(1,0,32'h100,0,0);drive_edge(1,0,32'h100,1,0);pass_if(1);end
   "M1F_CHK03_STALL_VALID":begin drive_edge(1,0,32'h100,0,0);drive_edge(0,0,0,0,0);pass_if(2);end
   "M1F_CHK04_EARLY_LAST":begin drive_edge(1,1,32'h100,1,0);pass_if(3);end
   "M1F_CHK05_LATE_LAST":begin drive_edge(1,1,32'h100,0,0);drive_edge(1,1,32'h101,0,0);drive_edge(1,1,32'h102,0,0);drive_edge(1,1,32'h103,0,0);pass_if(4);end
   "M1F_CHK06_MISSING_LAST":begin drive_edge(1,1,32'h100,0,0);drive_edge(1,1,32'h101,0,0);drive_edge(0,0,0,0,1);pass_if(5);end
   "M1F_CHK07_DUPLICATE_DATA":begin drive_edge(1,1,32'h100,0,0);drive_edge(1,1,32'h100,0,0);pass_if(6);end
   "M1F_CHK08_SKIPPED_DATA":begin drive_edge(1,1,32'h100,0,0);drive_edge(1,1,32'h102,0,0);pass_if(7);end
   default:$fatal(1,"unknown checker case");
  endcase
 end
endmodule
