`timescale 1ns/1ps
module tb_m1_random_system;
  import m1_axis_source_pkg::*;
  localparam integer MAX_WORDS=4096;
  localparam integer PW_W=$clog2(MAX_WORDS+1);
  localparam integer CYCLES=1200;
  typedef struct packed {logic[2:0] mode;logic[31:0] fixed_value;logic[31:0] counter_init;logic[30:0] prbs_seed;logic[PW_W-1:0] packet_words;logic continuous;logic[31:0] version;} cfg_t;

  logic clk=0,rst=1,cfg_commit_i=0,start_i=0,stop_i=0,error_clear_i=0;
  logic[2:0]shadow_mode_i=0;logic[31:0]shadow_fixed_value_i=0,shadow_counter_init_i=0;
  logic[30:0]shadow_prbs_seed_i=1;logic[PW_W-1:0]shadow_packet_words_i=4;logic shadow_continuous_i=0;
  logic[31:0]shadow_config_version_i=0,m_axis_tdata;logic m_axis_tvalid,m_axis_tready=0,m_axis_tlast;
  logic commit_accept_o,config_apply_o,commit_conflict_o,pending_valid_o,active_config_valid_o,busy_o,idle_o,stop_pending_o;
  logic[31:0]active_config_version_o,packet_seq_o,error_count_o;logic[63:0]total_transfer_count_o;
  logic[PW_W-1:0]last_completed_words_o;logic[M1_ERROR_BITS-1:0]sticky_error_o;logic[7:0]last_error_code_o;

  cfg_t ma,mp,sh,boundary;logic ma_valid=0,mp_valid=0,mrun=0,mstop=0,mvalid=0,mlast=0;
  logic[31:0]mdata=0,mseq=0,merr_count=0;logic[63:0]mtotal=0;logic[PW_W-1:0]midx=0,mlast_words=0;
  logic[M1_ERROR_BITS-1:0]msticky=0,events;logic[7:0]merr_code=0;
  logic m_commit_accept,m_apply,m_conflict;
  logic[31:0]rng,seed,stim_hash=32'h811C9DC5,ready_hash=32'hA5A5A5A5;
  logic[63:0]history[0:7];integer hist_ptr=0,cycle_count=0,fires=0,packets=0,stalls=0,error_cycles=0,no_progress=0,tail_stall_left=0,fd,i;
  logic saw_ready_0=0,saw_ready_1=0,saw_legal=0,saw_illegal=0,saw_commit=0,saw_start=0,saw_stop=0,saw_clear=0,saw_reset=0,saw_tail_stall=0,saw_single=0,saw_cont=0;
  string case_id,seed_text;
  always #5 clk=~clk;
  m1_top dut(.*);

  function automatic logic[31:0] rnd_next(input logic[31:0]s);rnd_next={s[30:0],s[31]^s[21]^s[1]^s[0]};endfunction
  function automatic logic[30:0] prbs_next_ref(input logic[30:0]s);prbs_next_ref={s[29:0],s[30]^s[27]};endfunction
  function automatic logic cfg_valid(input cfg_t c);cfg_valid=(c.mode<=M1_MODE_PRBS31)&&(c.packet_words!=0)&&(c.packet_words<=MAX_WORDS)&&((c.mode!=M1_MODE_PRBS31)||(c.prbs_seed!=0));endfunction
  function automatic logic[31:0] first_word(input cfg_t c);begin case(c.mode)M1_MODE_COUNTER:first_word=c.counter_init;M1_MODE_FIXED:first_word=c.fixed_value;M1_MODE_IMPULSE:first_word=c.fixed_value;M1_MODE_PRBS31:first_word={1'b0,c.prbs_seed};default:first_word=0;endcase end endfunction
  function automatic logic[31:0] next_word(input cfg_t c,input logic[31:0]d);begin case(c.mode)M1_MODE_COUNTER:next_word=d+1;M1_MODE_FIXED:next_word=c.fixed_value;M1_MODE_IMPULSE:next_word=0;M1_MODE_PRBS31:next_word={1'b0,prbs_next_ref(d[30:0])};default:next_word=0;endcase end endfunction
  function automatic logic[7:0] priority_code(input logic[M1_ERROR_BITS-1:0]e);begin
    if(e[ERR_INTERNAL_STATE_BIT])priority_code=ERR_INTERNAL_STATE;else if(e[ERR_INTERNAL_COUNT_BIT])priority_code=ERR_INTERNAL_COUNT;else if(e[ERR_COMMIT_CONFLICT_BIT])priority_code=ERR_COMMIT_CONFLICT;else if(e[ERR_CFG_MODE_BIT])priority_code=ERR_CFG_MODE;else if(e[ERR_CFG_PACKET_RANGE_BIT])priority_code=ERR_CFG_PACKET_RANGE;else if(e[ERR_CFG_PACKET_ZERO_BIT])priority_code=ERR_CFG_PACKET_ZERO;else if(e[ERR_CFG_PRBS_ZERO_BIT])priority_code=ERR_CFG_PRBS_ZERO;else if(e[ERR_START_BUSY_BIT])priority_code=ERR_START_BUSY;else if(e[ERR_START_NO_ACTIVE_BIT])priority_code=ERR_START_NO_ACTIVE;else if(e[ERR_STOP_ILLEGAL_BIT])priority_code=ERR_STOP_ILLEGAL;else priority_code=ERR_NONE;
  end endfunction
  task automatic dump_fail(input string why);begin
    $display("M1F_RANDOM_FAIL case=%s seed=%08h cycle=%0d why=%s",case_id,seed,cycle_count,why);
    $display("REF active_valid=%0b active_v=%08h pending_valid=%0b pending_v=%08h run=%0b stop=%0b idx=%0d data=%08h last=%0b",ma_valid,ma.version,mp_valid,mp.version,mrun,mstop,midx,mdata,mlast);
    for(i=0;i<8;i=i+1)$display("HIST[%0d]=%016h",i,history[(hist_ptr+i)&7]);$fatal(1,"classified randomized model mismatch");
  end endtask
  task automatic reset_model;begin ma='0;mp='0;ma_valid=0;mp_valid=0;mrun=0;mstop=0;mvalid=0;mlast=0;mdata=0;mseq=0;mtotal=0;midx=0;mlast_words=0;msticky=0;merr_count=0;merr_code=ERR_NONE;m_commit_accept=0;m_apply=0;m_conflict=0;end endtask
  task automatic model_edge;
    cfg_t old_active;
    logic fire,tail,valid_shadow,idle_apply,pending_capture,pending_apply,direct_apply,boundary_apply,legal_stop,accepted_start,keep_running;
    begin
      old_active=ma;sh.mode=shadow_mode_i;sh.fixed_value=shadow_fixed_value_i;sh.counter_init=shadow_counter_init_i;sh.prbs_seed=shadow_prbs_seed_i;sh.packet_words=shadow_packet_words_i;sh.continuous=shadow_continuous_i;sh.version=shadow_config_version_i;
      valid_shadow=cfg_valid(sh);fire=!rst&&mvalid&&m_axis_tready;tail=fire&&mlast;
      idle_apply=!rst&&!mrun&&cfg_commit_i&&!mp_valid&&valid_shadow;
      pending_capture=!rst&&mrun&&!tail&&cfg_commit_i&&!mp_valid&&valid_shadow;
      pending_apply=!rst&&tail&&mp_valid;direct_apply=!rst&&tail&&!mp_valid&&cfg_commit_i&&valid_shadow;boundary_apply=pending_apply||direct_apply;
      boundary=pending_apply?mp:(direct_apply?sh:ma);legal_stop=!rst&&stop_i&&mrun&&ma.continuous;
      accepted_start=!rst&&!mrun&&ma_valid&&!cfg_commit_i&&!stop_i&&start_i;
      keep_running=tail&&ma.continuous&&!mstop&&!legal_stop&&boundary.continuous;
      events=0;
      if(!rst)begin
        if(cfg_commit_i)begin if(mp_valid)events[ERR_COMMIT_CONFLICT_BIT]=1;else begin if(sh.mode>M1_MODE_PRBS31)events[ERR_CFG_MODE_BIT]=1;if(sh.packet_words>MAX_WORDS)events[ERR_CFG_PACKET_RANGE_BIT]=1;if(sh.packet_words==0)events[ERR_CFG_PACKET_ZERO_BIT]=1;if(sh.mode==M1_MODE_PRBS31&&sh.prbs_seed==0)events[ERR_CFG_PRBS_ZERO_BIT]=1;end end
        if(start_i&&mrun)events[ERR_START_BUSY_BIT]=1;
        if(start_i&&!mrun&&!ma_valid&&!cfg_commit_i&&!stop_i)events[ERR_START_NO_ACTIVE_BIT]=1;
        if(stop_i&&(!mrun||!ma.continuous))events[ERR_STOP_ILLEGAL_BIT]=1;
        if(mrun&&!ma_valid)events[ERR_INTERNAL_STATE_BIT]=1;
        if(mrun&&((ma.packet_words==0)||(ma.packet_words>MAX_WORDS)||(midx>=ma.packet_words)))events[ERR_INTERNAL_COUNT_BIT]=1;
      end
      if(rst)begin reset_model();end else begin
        m_commit_accept=idle_apply||pending_capture||direct_apply;m_apply=idle_apply||boundary_apply;m_conflict=cfg_commit_i&&mp_valid;
        if(|events)begin msticky=error_clear_i?events:(msticky|events);if(error_clear_i)merr_count=1;else if(merr_count!=32'hFFFFFFFF)merr_count=merr_count+1;merr_code=priority_code(events);error_cycles=error_cycles+1;end else if(error_clear_i)begin msticky=0;merr_count=0;merr_code=ERR_NONE;end
        if(idle_apply)begin ma=sh;ma_valid=1;end
        if(pending_capture)begin mp=sh;mp_valid=1;end
        if(pending_apply)begin ma=mp;ma_valid=1;mp_valid=0;end else if(direct_apply)begin ma=sh;ma_valid=1;end
        if(legal_stop&&!tail)mstop=1;
        if(accepted_start)begin mrun=1;mstop=0;midx=0;mdata=first_word(old_active);mvalid=1;mlast=(old_active.packet_words==1);end
        else if(fire)begin
          fires=fires+1;mtotal=mtotal+1;
          if(tail)begin packets=packets+1;mseq=mseq+1;mlast_words=old_active.packet_words;mstop=0;
            if(keep_running)begin mrun=1;midx=0;mdata=boundary_apply?first_word(boundary):((old_active.mode==M1_MODE_IMPULSE)?old_active.fixed_value:next_word(old_active,mdata));mvalid=1;mlast=(boundary.packet_words==1);end
            else begin mrun=0;midx=0;mdata=0;mvalid=0;mlast=0;end
          end else begin midx=midx+1;mdata=next_word(old_active,mdata);mvalid=1;mlast=((midx)==(old_active.packet_words-1));end
        end
      end
      if(!rst&&mvalid&&!m_axis_tready)stalls=stalls+1;
      history[hist_ptr]={cycle_count[15:0],rst,cfg_commit_i,start_i,stop_i,error_clear_i,m_axis_tready,shadow_mode_i,shadow_continuous_i,shadow_packet_words_i,shadow_config_version_i[15:0],mdata[7:0]};hist_ptr=(hist_ptr+1)&7;
      stim_hash=rnd_next(stim_hash)^{24'd0,rst,cfg_commit_i,start_i,stop_i,error_clear_i,shadow_mode_i};ready_hash=rnd_next(ready_hash)^{31'd0,m_axis_tready};
      if(fire||rst||cfg_commit_i||start_i||stop_i||error_clear_i)no_progress=0;else no_progress=no_progress+1;if(no_progress>250)dump_fail("no-progress watchdog");
      #1;
      if(m_axis_tdata!==mdata||m_axis_tvalid!==mvalid||m_axis_tlast!==mlast)dump_fail("AXIS slot");
      if(commit_accept_o!==m_commit_accept||config_apply_o!==m_apply||commit_conflict_o!==m_conflict)dump_fail("commit pulses");
      if(pending_valid_o!==mp_valid||active_config_valid_o!==ma_valid||active_config_version_o!==ma.version)dump_fail("configuration state/version");
      if(busy_o!==mrun||idle_o!==!mrun||stop_pending_o!==mstop||packet_seq_o!==mseq)dump_fail("run state");
      if(total_transfer_count_o!==mtotal||last_completed_words_o!==mlast_words)dump_fail("counters");
      if(sticky_error_o!==msticky||error_count_o!==merr_count||last_error_code_o!==merr_code)dump_fail("error status");
    end
  endtask

  always @(posedge clk)begin cycle_count=cycle_count+1;if(cycle_count>CYCLES+20)$fatal(1,"global watchdog");model_edge();end

  task automatic random_drive(input integer n);logic[31:0]r,t;integer words;begin
    @(negedge clk);rng=rnd_next(rng);r=rng;
    shadow_fixed_value_i=rnd_next(r);shadow_counter_init_i=rnd_next(shadow_fixed_value_i);t=rnd_next(shadow_counter_init_i);shadow_prbs_seed_i=t[30:0];shadow_config_version_i=rnd_next(t);
    shadow_mode_i=(r[7:5]==3'b111)?3'd7:r[1:0];
    if(r[11:8]==4'h0)words=0;else if(r[11:8]==4'hF)words=4097;else words=1+(r[7:0]%16);shadow_packet_words_i=words[PW_W-1:0];shadow_continuous_i=r[12];
    cfg_commit_i=(r[16:13]==4'h3);start_i=(r[20:17]==4'h5);stop_i=(r[24:21]==4'h9);error_clear_i=(r[28:25]==4'hA);rst=(r[31:24]==8'hA5);
    if(n==0)begin rst=0;shadow_mode_i=M1_MODE_COUNTER;shadow_counter_init_i=32'h10000000;shadow_prbs_seed_i=31'h12345678;shadow_packet_words_i=5;shadow_continuous_i=1;shadow_config_version_i=32'h1;cfg_commit_i=1;start_i=0;stop_i=0;end
    if(n==1)begin cfg_commit_i=0;start_i=1;stop_i=0;rst=0;end
    if(n==50)begin shadow_mode_i=7;cfg_commit_i=1;rst=0;end
    if(n==150)begin error_clear_i=1;rst=0;end
    if(n==300)begin rst=1;cfg_commit_i=1;start_i=1;stop_i=1;error_clear_i=1;end
    if(n==301)begin rst=0;cfg_commit_i=0;start_i=0;stop_i=0;error_clear_i=0;end
    if(tail_stall_left>0)begin m_axis_tready=0;tail_stall_left=tail_stall_left-1;end else if(mvalid&&mlast&&r[4])begin tail_stall_left=1+(r[10:8]);m_axis_tready=0;saw_tail_stall=1;end else m_axis_tready=r[0]|r[3];
    saw_ready_0|=!m_axis_tready;saw_ready_1|=m_axis_tready;saw_legal|=cfg_valid(sh);saw_illegal|=!cfg_valid(sh);saw_commit|=cfg_commit_i;saw_start|=start_i;saw_stop|=stop_i;saw_clear|=error_clear_i;saw_reset|=rst;saw_single|=!shadow_continuous_i;saw_cont|=shadow_continuous_i;
  end endtask

  initial begin
    for(i=0;i<8;i=i+1)history[i]=0;
    if(!$value$plusargs("M1_CASE=%s",case_id))$fatal(1,"M1_CASE required");if(!$value$plusargs("M1_SEED=%h",seed))$fatal(1,"M1_SEED required");rng=seed;
    repeat(3)@(posedge clk);@(negedge clk);rst=0;
    for(i=0;i<CYCLES;i=i+1)random_drive(i);
    @(negedge clk);rst=0;cfg_commit_i=0;start_i=0;stop_i=0;error_clear_i=0;m_axis_tready=0;@(posedge clk);#2;
    if(!(saw_ready_0&&saw_ready_1&&saw_legal&&saw_illegal&&saw_commit&&saw_start&&saw_stop&&saw_clear&&saw_reset&&saw_tail_stall&&saw_single&&saw_cont))dump_fail("coverage obligation");
    $display("M1F_SIGNATURE seed=%08h stim=%08h ready=%08h fires=%0d packets=%0d stalls=%0d errors=%0d sticky=%03h count=%0d code=%02h version=%08h",seed,stim_hash,ready_hash,fires,packets,stalls,error_cycles,msticky,merr_count,merr_code,ma.version);
    $display("%s_PASS",case_id);fd=$fopen("m1f_signature.txt","w");$fdisplay(fd,"seed=%08h stim=%08h ready=%08h fires=%0d packets=%0d stalls=%0d errors=%0d sticky=%03h count=%0d code=%02h version=%08h",seed,stim_hash,ready_hash,fires,packets,stalls,error_cycles,msticky,merr_count,merr_code,ma.version);$fclose(fd);fd=$fopen("m1f_random.pass","w");$fdisplay(fd,"PASS");$fclose(fd);$finish;
  end
endmodule
