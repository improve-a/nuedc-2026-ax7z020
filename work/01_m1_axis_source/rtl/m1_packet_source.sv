`timescale 1ns/1ps

module m1_packet_source #(
    parameter integer DATA_W = m1_axis_source_pkg::M1_DEFAULT_DATA_W,
    parameter integer MAX_PACKET_WORDS = m1_axis_source_pkg::M1_DEFAULT_MAX_PACKET_WORDS,
    parameter integer PRBS_W = m1_axis_source_pkg::M1_DEFAULT_PRBS_W,
    parameter integer PACKET_SEQ_W = m1_axis_source_pkg::M1_DEFAULT_PACKET_SEQ_W,
    parameter integer CONFIG_VERSION_W = m1_axis_source_pkg::M1_DEFAULT_CONFIG_VERSION_W
) (
    input logic clk,
    input logic rst,
    input logic cfg_commit_i,
    input logic start_i,
    input logic stop_i,
    input logic [2:0] mode_i,
    input logic [DATA_W-1:0] fixed_value_i,
    input logic [DATA_W-1:0] counter_init_i,
    input logic [PRBS_W-1:0] prbs_seed_i,
    input logic [$clog2(MAX_PACKET_WORDS+1)-1:0] packet_words_i,
    input logic continuous_i,
    input logic [CONFIG_VERSION_W-1:0] config_version_i,
    output logic [DATA_W-1:0] m_axis_tdata,
    output logic m_axis_tvalid,
    input logic m_axis_tready,
    output logic m_axis_tlast,
    output logic commit_accept_o,
    output logic config_apply_o,
    output logic commit_conflict_o,
    output logic pending_valid_o,
    output logic active_config_valid_o,
    output logic [CONFIG_VERSION_W-1:0] active_config_version_o,
    output logic busy_o,
    output logic idle_o,
    output logic stop_pending_o,
    output logic [PACKET_SEQ_W-1:0] packet_seq_o,
    output logic [63:0] total_transfer_count_o,
    output logic [$clog2(MAX_PACKET_WORDS+1)-1:0] last_completed_words_o,
    output logic [m1_axis_source_pkg::M1_ERROR_BITS-1:0] error_events_o
);
    import m1_axis_source_pkg::*;

    localparam integer PACKET_WORDS_W = $clog2(MAX_PACKET_WORDS + 1);
    localparam integer WORD_INDEX_W = (MAX_PACKET_WORDS <= 1) ? 1 : $clog2(MAX_PACKET_WORDS);

    typedef struct packed {
        logic [2:0] mode;
        logic [DATA_W-1:0] fixed_value;
        logic [DATA_W-1:0] counter_init;
        logic [PRBS_W-1:0] prbs_seed;
        logic [PACKET_WORDS_W-1:0] packet_words;
        logic continuous;
        logic [CONFIG_VERSION_W-1:0] version;
    } config_t;

    config_t shadow_config;
    config_t active_config_q;
    config_t pending_config_q;
    config_t boundary_config;
    config_t pattern_config;
    logic active_config_valid_q;
    logic pending_valid_q;
    logic running_q;
    logic stop_pending_q;
    logic [WORD_INDEX_W-1:0] word_index_q;

    logic shadow_mode_valid;
    logic shadow_packet_valid;
    logic shadow_prbs_valid;
    logic shadow_config_valid;
    logic accepted_start_event;
    logic axis_fire;
    logic tail_fire;
    logic idle_apply_event;
    logic pending_capture_event;
    logic pending_apply_event;
    logic direct_tail_apply_event;
    logic boundary_apply_event;
    logic commit_conflict_event;
    logic legal_stop_event;
    logic continue_after_tail;
    logic pattern_load;
    logic pattern_advance;
    logic [DATA_W-1:0] pattern_data_current;
    logic [DATA_W-1:0] pattern_data_next;

    function automatic logic [DATA_W-1:0] initial_data(input config_t cfg);
        begin
            case (cfg.mode)
                M1_MODE_COUNTER: initial_data = cfg.counter_init;
                M1_MODE_FIXED:   initial_data = cfg.fixed_value;
                M1_MODE_IMPULSE: initial_data = cfg.fixed_value;
                M1_MODE_PRBS31:  initial_data = {{(DATA_W-PRBS_W){1'b0}},cfg.prbs_seed};
                default:         initial_data = {DATA_W{1'b0}};
            endcase
        end
    endfunction

    initial begin
        if (DATA_W < PRBS_W) $error("m1_packet_source requires DATA_W >= PRBS_W");
        if (PRBS_W != 31) $error("m1_packet_source implements PRBS31 only");
        if (MAX_PACKET_WORDS < 1) $error("m1_packet_source requires MAX_PACKET_WORDS >= 1");
        if (PACKET_SEQ_W < 1 || CONFIG_VERSION_W < 1) $error("m1_packet_source invalid counter width");
    end

    always_comb begin
        shadow_config.mode = mode_i;
        shadow_config.fixed_value = fixed_value_i;
        shadow_config.counter_init = counter_init_i;
        shadow_config.prbs_seed = prbs_seed_i;
        shadow_config.packet_words = packet_words_i;
        shadow_config.continuous = continuous_i;
        shadow_config.version = config_version_i;
    end

    assign shadow_mode_valid = (mode_i <= M1_MODE_PRBS31);
    assign shadow_packet_valid = (packet_words_i != {PACKET_WORDS_W{1'b0}}) &&
                                 (packet_words_i <= MAX_PACKET_WORDS);
    assign shadow_prbs_valid = (mode_i != M1_MODE_PRBS31) ||
                               (prbs_seed_i != {PRBS_W{1'b0}});
    assign shadow_config_valid = shadow_mode_valid && shadow_packet_valid && shadow_prbs_valid;

    always_comb begin
        error_events_o = {M1_ERROR_BITS{1'b0}};
        if (!rst) begin
            if (cfg_commit_i) begin
                if (pending_valid_q) begin
                    error_events_o[ERR_COMMIT_CONFLICT_BIT] = 1'b1;
                end else begin
                    if (!shadow_mode_valid)
                        error_events_o[ERR_CFG_MODE_BIT] = 1'b1;
                    if (packet_words_i > MAX_PACKET_WORDS)
                        error_events_o[ERR_CFG_PACKET_RANGE_BIT] = 1'b1;
                    if (packet_words_i == {PACKET_WORDS_W{1'b0}})
                        error_events_o[ERR_CFG_PACKET_ZERO_BIT] = 1'b1;
                    if ((mode_i == M1_MODE_PRBS31) && (prbs_seed_i == {PRBS_W{1'b0}}))
                        error_events_o[ERR_CFG_PRBS_ZERO_BIT] = 1'b1;
                end
            end
            if (start_i && running_q)
                error_events_o[ERR_START_BUSY_BIT] = 1'b1;
            if (start_i && !running_q && !active_config_valid_q && !cfg_commit_i && !stop_i)
                error_events_o[ERR_START_NO_ACTIVE_BIT] = 1'b1;
            if (stop_i && (!running_q || !active_config_q.continuous))
                error_events_o[ERR_STOP_ILLEGAL_BIT] = 1'b1;
            if (running_q && !active_config_valid_q)
                error_events_o[ERR_INTERNAL_STATE_BIT] = 1'b1;
            if (running_q && ((active_config_q.packet_words == {PACKET_WORDS_W{1'b0}}) ||
                (active_config_q.packet_words > MAX_PACKET_WORDS) ||
                (word_index_q >= active_config_q.packet_words)))
                error_events_o[ERR_INTERNAL_COUNT_BIT] = 1'b1;
        end
    end

    assign accepted_start_event = !rst && !running_q && active_config_valid_q &&
                                  !cfg_commit_i && !stop_i && start_i;
    assign axis_fire = !rst && m_axis_tvalid && m_axis_tready;
    assign tail_fire = axis_fire && m_axis_tlast;

    assign commit_conflict_event = !rst && cfg_commit_i && pending_valid_q;
    assign idle_apply_event = !rst && !running_q && cfg_commit_i &&
                              !pending_valid_q && shadow_config_valid;
    assign pending_capture_event = !rst && running_q && !tail_fire && cfg_commit_i &&
                                   !pending_valid_q && shadow_config_valid;
    assign pending_apply_event = !rst && tail_fire && pending_valid_q;
    assign direct_tail_apply_event = !rst && tail_fire && !pending_valid_q &&
                                     cfg_commit_i && shadow_config_valid;
    assign boundary_apply_event = pending_apply_event || direct_tail_apply_event;

    always_comb begin
        if (pending_apply_event)
            boundary_config = pending_config_q;
        else if (direct_tail_apply_event)
            boundary_config = shadow_config;
        else
            boundary_config = active_config_q;
    end

    assign legal_stop_event = !rst && stop_i && running_q && active_config_q.continuous;
    assign continue_after_tail = tail_fire && active_config_q.continuous &&
                                 !stop_pending_q && !legal_stop_event &&
                                 boundary_config.continuous;

    always_comb begin
        if (accepted_start_event)
            pattern_config = active_config_q;
        else if (boundary_apply_event)
            pattern_config = boundary_config;
        else
            pattern_config = active_config_q;
    end
    assign pattern_load = accepted_start_event || boundary_apply_event;
    assign pattern_advance = axis_fire;

    m1_pattern_engine #(.DATA_W(DATA_W),.PRBS_W(PRBS_W)) u_pattern_engine (
        .clk(clk),.rst(rst),.load_i(pattern_load),.advance_i(pattern_advance),
        .packet_first_i((word_index_q == {WORD_INDEX_W{1'b0}}) || accepted_start_event || boundary_apply_event),
        .mode_i(pattern_config.mode),.fixed_value_i(pattern_config.fixed_value),
        .counter_init_i(pattern_config.counter_init),.prbs_seed_i(pattern_config.prbs_seed),
        .data_o(pattern_data_current),.next_data_o(pattern_data_next)
    );

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            active_config_q <= '0;
            pending_config_q <= '0;
            active_config_valid_q <= 1'b0;
            pending_valid_q <= 1'b0;
            commit_accept_o <= 1'b0;
            config_apply_o <= 1'b0;
            commit_conflict_o <= 1'b0;
        end else begin
            commit_accept_o <= idle_apply_event || pending_capture_event || direct_tail_apply_event;
            config_apply_o <= idle_apply_event || boundary_apply_event;
            commit_conflict_o <= commit_conflict_event;
            if (idle_apply_event) begin
                active_config_q <= shadow_config;
                active_config_valid_q <= 1'b1;
            end
            if (pending_capture_event) begin
                pending_config_q <= shadow_config;
                pending_valid_q <= 1'b1;
            end
            if (pending_apply_event) begin
                active_config_q <= pending_config_q;
                active_config_valid_q <= 1'b1;
                pending_valid_q <= 1'b0;
            end else if (direct_tail_apply_event) begin
                active_config_q <= shadow_config;
                active_config_valid_q <= 1'b1;
            end
        end
    end

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            running_q <= 1'b0;
            stop_pending_q <= 1'b0;
            word_index_q <= {WORD_INDEX_W{1'b0}};
            packet_seq_o <= {PACKET_SEQ_W{1'b0}};
            total_transfer_count_o <= 64'd0;
            last_completed_words_o <= {PACKET_WORDS_W{1'b0}};
            m_axis_tdata <= {DATA_W{1'b0}};
            m_axis_tvalid <= 1'b0;
            m_axis_tlast <= 1'b0;
        end else begin
            if (legal_stop_event && !tail_fire)
                stop_pending_q <= 1'b1;

            if (accepted_start_event) begin
                running_q <= 1'b1;
                stop_pending_q <= 1'b0;
                word_index_q <= {WORD_INDEX_W{1'b0}};
                m_axis_tdata <= initial_data(active_config_q);
                m_axis_tvalid <= 1'b1;
                m_axis_tlast <= (active_config_q.packet_words ==
                                 {{(PACKET_WORDS_W-1){1'b0}},1'b1});
            end else if (axis_fire) begin
                total_transfer_count_o <= total_transfer_count_o + 1'b1;
                if (tail_fire) begin
                    packet_seq_o <= packet_seq_o + 1'b1;
                    last_completed_words_o <= active_config_q.packet_words;
                    stop_pending_q <= 1'b0;
                    if (continue_after_tail) begin
                        word_index_q <= {WORD_INDEX_W{1'b0}};
                        if (boundary_apply_event)
                            m_axis_tdata <= initial_data(boundary_config);
                        else if (active_config_q.mode == M1_MODE_IMPULSE)
                            m_axis_tdata <= active_config_q.fixed_value;
                        else
                            m_axis_tdata <= pattern_data_next;
                        m_axis_tvalid <= 1'b1;
                        m_axis_tlast <= (boundary_config.packet_words ==
                                         {{(PACKET_WORDS_W-1){1'b0}},1'b1});
                    end else begin
                        running_q <= 1'b0;
                        word_index_q <= {WORD_INDEX_W{1'b0}};
                        m_axis_tdata <= {DATA_W{1'b0}};
                        m_axis_tvalid <= 1'b0;
                        m_axis_tlast <= 1'b0;
                    end
                end else begin
                    word_index_q <= word_index_q + 1'b1;
                    m_axis_tdata <= pattern_data_next;
                    m_axis_tvalid <= 1'b1;
                    m_axis_tlast <= ((word_index_q + 1'b1) ==
                                     (active_config_q.packet_words - 1'b1));
                end
            end
        end
    end

    assign pending_valid_o = pending_valid_q;
    assign active_config_valid_o = active_config_valid_q;
    assign active_config_version_o = active_config_q.version;
    assign busy_o = running_q;
    assign idle_o = !running_q;
    assign stop_pending_o = stop_pending_q;

    wire unused_pattern_current = ^pattern_data_current;
endmodule
