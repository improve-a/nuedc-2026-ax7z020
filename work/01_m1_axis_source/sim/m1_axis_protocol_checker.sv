`timescale 1ns/1ps
module m1_axis_protocol_checker(
  input logic clk,input logic rst,input logic[31:0]tdata,input logic tvalid,input logic tready,input logic tlast,
  input logic stream_end_i,input logic[15:0]packet_words_i,input logic[31:0]counter_init_i,
  output logic[7:0]detected_o
);
  localparam integer STALL_DATA=0,STALL_LAST=1,STALL_VALID=2,EARLY_LAST=3,LATE_LAST=4,MISSING_LAST=5,DUP_DATA=6,SKIP_DATA=7;
  logic held=0;logic[31:0]held_data=0,expected=0,previous=0;logic held_last=0;logic[15:0]index=0;logic have_previous=0;
  always_ff@(posedge clk or posedge rst)begin
    if(rst)begin detected_o<=0;held<=0;held_data<=0;held_last<=0;expected<=counter_init_i;previous<=0;index<=0;have_previous<=0;end
    else begin
      if(held)begin if(!tvalid)detected_o[STALL_VALID]<=1;else begin if(tdata!=held_data)detected_o[STALL_DATA]<=1;if(tlast!=held_last)detected_o[STALL_LAST]<=1;end end
      held<=tvalid&&!tready;if(tvalid&&!tready)begin held_data<=tdata;held_last<=tlast;end
      if(tvalid&&tready)begin
        if(tlast&&(index<packet_words_i-1))detected_o[EARLY_LAST]<=1;
        if(!tlast&&(index==packet_words_i-1))detected_o[LATE_LAST]<=1;
        if(tdata!=expected)begin if(have_previous&&tdata==previous)detected_o[DUP_DATA]<=1;else detected_o[SKIP_DATA]<=1;end
        previous<=tdata;have_previous<=1;expected<=tdata+1;
        if(tlast)index<=0;else index<=index+1;
      end
      if(stream_end_i&&((index!=0)||!have_previous))detected_o[MISSING_LAST]<=1;
    end
  end
endmodule
