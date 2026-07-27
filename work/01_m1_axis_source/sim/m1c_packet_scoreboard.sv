`timescale 1ns/1ps

module m1c_packet_scoreboard #(
    parameter integer DATA_W = 32,
    parameter integer MAX_PACKET_WORDS = 4096,
    parameter integer PRBS_W = 31,
    parameter integer PACKET_SEQ_W = 32
) (
    input logic clk,
    input logic rst,
    input logic start_i,
    input logic [2:0] mode_i,
    input logic [DATA_W-1:0] fixed_value_i,
    input logic [DATA_W-1:0] counter_init_i,
    input logic [PRBS_W-1:0] prbs_seed_i,
    input logic [$clog2(MAX_PACKET_WORDS+1)-1:0] packet_words_i,
    input logic continuous_i,
    input logic [DATA_W-1:0] m_axis_tdata,
    input logic m_axis_tvalid,
    input logic m_axis_tready,
    input logic m_axis_tlast,
    input logic running_i,
    input logic [PACKET_SEQ_W-1:0] packet_seq_i
);
    localparam integer PACKET_WORDS_W = $clog2(MAX_PACKET_WORDS + 1);
    localparam logic [2:0] MODE_COUNTER = 3'd0;
    localparam logic [2:0] MODE_FIXED = 3'd1;
    localparam logic [2:0] MODE_IMPULSE = 3'd2;
    localparam logic [2:0] MODE_PRBS31 = 3'd3;

    logic reference_active;
    logic [2:0] reference_mode;
    logic [DATA_W-1:0] reference_fixed;
    logic [PACKET_WORDS_W-1:0] reference_words;
    logic reference_continuous;
    logic [PACKET_WORDS_W-1:0] reference_index;
    logic [DATA_W-1:0] expected_data;
    logic [PACKET_SEQ_W-1:0] expected_packet_seq;

    function automatic logic [30:0] reference_prbs31_next(input logic [30:0] state);
        reference_prbs31_next = {state[29:0], state[30] ^ state[27]};
    endfunction

    always @(posedge clk) begin
        if (rst) begin
            reference_active = 1'b0;
            reference_mode = MODE_COUNTER;
            reference_fixed = {DATA_W{1'b0}};
            reference_words = {{(PACKET_WORDS_W-1){1'b0}},1'b1};
            reference_continuous = 1'b0;
            reference_index = {PACKET_WORDS_W{1'b0}};
            expected_data = {DATA_W{1'b0}};
            expected_packet_seq = {PACKET_SEQ_W{1'b0}};
        end else begin
            if (!running_i && start_i) begin
                reference_active = 1'b1;
                reference_mode = mode_i;
                reference_fixed = fixed_value_i;
                reference_words = packet_words_i;
                reference_continuous = continuous_i;
                reference_index = {PACKET_WORDS_W{1'b0}};
                case (mode_i)
                    MODE_COUNTER: expected_data = counter_init_i;
                    MODE_FIXED:   expected_data = fixed_value_i;
                    MODE_IMPULSE: expected_data = fixed_value_i;
                    MODE_PRBS31:  expected_data = {{(DATA_W-PRBS_W){1'b0}},prbs_seed_i};
                    default:      $fatal(1,"M1-C scoreboard illegal accepted mode");
                endcase
            end

            if (m_axis_tvalid && m_axis_tready) begin
                if (!reference_active)
                    $fatal(1,"M1-C scoreboard transfer without active run");
                if (m_axis_tdata !== expected_data)
                    $fatal(1,"M1-C data mismatch index=%0d expected=%08h actual=%08h",
                           reference_index,expected_data,m_axis_tdata);
                if (m_axis_tlast !== (reference_index == reference_words-1'b1))
                    $fatal(1,"M1-C TLAST mismatch index=%0d words=%0d last=%b",
                           reference_index,reference_words,m_axis_tlast);

                if (m_axis_tlast) begin
                    expected_packet_seq = expected_packet_seq + 1'b1;
                    if (reference_continuous) begin
                        reference_index = {PACKET_WORDS_W{1'b0}};
                        case (reference_mode)
                            MODE_COUNTER: expected_data = expected_data + 1'b1;
                            MODE_FIXED:   expected_data = reference_fixed;
                            MODE_IMPULSE: expected_data = reference_fixed;
                            MODE_PRBS31:  expected_data = {{(DATA_W-PRBS_W){1'b0}},
                                                           reference_prbs31_next(expected_data[30:0])};
                            default:      $fatal(1,"M1-C scoreboard bad mode at tail");
                        endcase
                    end else begin
                        reference_active = 1'b0;
                    end
                end else begin
                    reference_index = reference_index + 1'b1;
                    case (reference_mode)
                        MODE_COUNTER: expected_data = expected_data + 1'b1;
                        MODE_FIXED:   expected_data = reference_fixed;
                        MODE_IMPULSE: expected_data = {DATA_W{1'b0}};
                        MODE_PRBS31:  expected_data = {{(DATA_W-PRBS_W){1'b0}},
                                                       reference_prbs31_next(expected_data[30:0])};
                        default:      $fatal(1,"M1-C scoreboard bad mode");
                    endcase
                end
            end
        end

        #1;
        if (rst) begin
            if (m_axis_tvalid !== 1'b0 || m_axis_tdata !== {DATA_W{1'b0}} ||
                m_axis_tlast !== 1'b0 || running_i !== 1'b0 ||
                packet_seq_i !== {PACKET_SEQ_W{1'b0}})
                $fatal(1,"M1-C reset output mismatch");
        end else begin
            if (packet_seq_i !== expected_packet_seq)
                $fatal(1,"M1-C packet sequence mismatch expected=%0d actual=%0d",
                       expected_packet_seq,packet_seq_i);
            if (running_i !== reference_active)
                $fatal(1,"M1-C running mismatch expected=%b actual=%b",reference_active,running_i);
        end
    end
endmodule
