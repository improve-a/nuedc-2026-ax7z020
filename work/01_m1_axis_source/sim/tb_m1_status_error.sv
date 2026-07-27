`timescale 1ns/1ps
module tb_m1_status_error;
    import m1_axis_source_pkg::*;
    logic clk=0,rst=1,error_clear_i=0;
    logic [M1_ERROR_BITS-1:0] error_events_i=0,sticky_error_o;
    logic [2:0] error_count_o;
    logic [7:0] last_error_code_o;
    string case_id; integer fd,i;
    always #5 clk=~clk;
    m1_status_error #(.ERROR_COUNT_W(3)) dut(.*);
    task automatic reset_dut;begin @(negedge clk);rst=1;error_clear_i=0;error_events_i=0;repeat(2)@(posedge clk);@(negedge clk);rst=0;end endtask
    task automatic drive_event(input logic[M1_ERROR_BITS-1:0]e,input logic clear);begin @(negedge clk);error_events_i=e;error_clear_i=clear;@(posedge clk);#1;@(negedge clk);error_events_i=0;error_clear_i=0;end endtask
    task automatic done;begin $display("M1E_UNIT_STATS case=%s sticky=%03h count=%0d code=%02h",case_id,sticky_error_o,error_count_o,last_error_code_o);$display("%s_PASS",case_id);fd=$fopen("m1e_unit.pass","w");$fdisplay(fd,"PASS");$fclose(fd);$finish;end endtask
    initial begin
      if(!$value$plusargs("M1_CASE=%s",case_id))$fatal(1,"M1_CASE required");reset_dut();
      case(case_id)
       "M1E_UNIT01_SINGLE_ERROR":begin drive_event(10'b00_1000_0000,0);if(!sticky_error_o[ERR_START_BUSY_BIT]||error_count_o!=1||last_error_code_o!=ERR_START_BUSY)$fatal(1,"single");done();end
       "M1E_UNIT02_MULTI_PRIORITY":begin drive_event((1<<ERR_COMMIT_CONFLICT_BIT)|(1<<ERR_CFG_MODE_BIT)|(1<<ERR_STOP_ILLEGAL_BIT),0);if(error_count_o!=1||last_error_code_o!=ERR_COMMIT_CONFLICT||$countones(sticky_error_o)!=3)$fatal(1,"multi");done();end
       "M1E_UNIT03_CLEAR":begin drive_event(1<<ERR_CFG_MODE_BIT,0);drive_event(1<<ERR_STOP_ILLEGAL_BIT,0);drive_event(0,1);if(sticky_error_o!=0||error_count_o!=0||last_error_code_o!=ERR_NONE)$fatal(1,"clear");done();end
       "M1E_UNIT04_CLEAR_WITH_NEW":begin drive_event(1<<ERR_STOP_ILLEGAL_BIT,0);drive_event((1<<ERR_CFG_MODE_BIT)|(1<<ERR_CFG_PACKET_ZERO_BIT),1);if(sticky_error_o!=((1<<ERR_CFG_MODE_BIT)|(1<<ERR_CFG_PACKET_ZERO_BIT))||error_count_o!=1||last_error_code_o!=ERR_CFG_MODE)$fatal(1,"clear new");done();end
       "M1E_UNIT05_SATURATION":begin for(i=0;i<10;i=i+1)drive_event(1<<ERR_START_BUSY_BIT,0);if(error_count_o!=3'b111)$fatal(1,"saturation");done();end
       default:$fatal(1,"unknown unit case");
      endcase
    end
endmodule
