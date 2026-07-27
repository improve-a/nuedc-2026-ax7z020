`timescale 1ns/1ps

module tb_m1_pattern_engine;
    import m1_axis_source_pkg::*;

    localparam integer DATA_W = 32;
    localparam integer PRBS_W = 31;

    logic clk = 1'b0;
    logic rst = 1'b1;
    logic load_i = 1'b0;
    logic advance_i = 1'b0;
    logic packet_first_i = 1'b0;
    logic [2:0] mode_i = M1_MODE_COUNTER;
    logic [DATA_W-1:0] fixed_value_i = '0;
    logic [DATA_W-1:0] counter_init_i = '0;
    logic [PRBS_W-1:0] prbs_seed_i = '0;
    logic [DATA_W-1:0] data_o;
    string case_id;
    integer pass_fd;

    always #5 clk = ~clk;

    m1_pattern_engine #(
        .DATA_W(DATA_W),
        .PRBS_W(PRBS_W)
    ) dut (
        .clk(clk),
        .rst(rst),
        .load_i(load_i),
        .advance_i(advance_i),
        .packet_first_i(packet_first_i),
        .mode_i(mode_i),
        .fixed_value_i(fixed_value_i),
        .counter_init_i(counter_init_i),
        .prbs_seed_i(prbs_seed_i),
        .data_o(data_o)
    );

    // Deliberately independent of the DUT package helper.
    function automatic logic [30:0] reference_prbs31_next(input logic [30:0] state);
        reference_prbs31_next = {state[29:0], state[30] ^ state[27]};
    endfunction

    function automatic logic [31:0] kat_word(input integer index);
        begin
            case (index)
                0: kat_word = 32'h1234_5678;
                1: kat_word = 32'h2468_ACF0;
                2: kat_word = 32'h48D1_59E0;
                3: kat_word = 32'h11A2_B3C0;
                4: kat_word = 32'h2345_6780;
                5: kat_word = 32'h468A_CF00;
                6: kat_word = 32'h0D15_9E01;
                7: kat_word = 32'h1A2B_3C03;
                default: kat_word = 32'hXXXX_XXXX;
            endcase
        end
    endfunction

    task automatic reset_dut;
        begin
            rst = 1'b1;
            load_i = 1'b0;
            advance_i = 1'b0;
            packet_first_i = 1'b0;
            repeat (2) @(posedge clk);
            @(negedge clk);
            rst = 1'b0;
            @(posedge clk);
            #1;
        end
    endtask

    task automatic load_pattern(
        input logic [2:0] mode,
        input logic [31:0] fixed_value,
        input logic [31:0] counter_init,
        input logic [30:0] prbs_seed
    );
        begin
            @(negedge clk);
            mode_i = mode;
            fixed_value_i = fixed_value;
            counter_init_i = counter_init;
            prbs_seed_i = prbs_seed;
            load_i = 1'b1;
            advance_i = 1'b0;
            @(posedge clk);
            #1;
            load_i = 1'b0;
        end
    endtask

    task automatic expect_and_advance(
        input logic [31:0] expected,
        input logic packet_first
    );
        begin
            @(negedge clk);
            packet_first_i = packet_first;
            advance_i = 1'b1;
            #1;
            if (data_o !== expected)
                $fatal(1, "%s data mismatch expected=%08h actual=%08h packet_first=%0d",
                       case_id, expected, data_o, packet_first);
            @(posedge clk);
            #1;
            advance_i = 1'b0;
        end
    endtask

    task automatic run_fixed;
        integer i;
        begin
            load_pattern(M1_MODE_FIXED, 32'hA5A5_5A5A, '0, 31'h1);
            for (i = 0; i < 8; i = i + 1)
                expect_and_advance(32'hA5A5_5A5A, i == 0);
        end
    endtask

    task automatic run_counter;
        integer i;
        begin
            load_pattern(M1_MODE_COUNTER, '0, 32'h1020_3040, 31'h1);
            for (i = 0; i < 8; i = i + 1)
                expect_and_advance(32'h1020_3040 + i, (i == 0) || (i == 4));
        end
    endtask

    task automatic run_impulse;
        integer i;
        logic [31:0] expected;
        begin
            load_pattern(M1_MODE_IMPULSE, 32'h7FFF_0001, '0, 31'h1);
            for (i = 0; i < 8; i = i + 1) begin
                expected = ((i == 0) || (i == 4)) ? 32'h7FFF_0001 : 32'h0000_0000;
                expect_and_advance(expected, (i == 0) || (i == 4));
            end
        end
    endtask

    task automatic run_prbs_reference(input logic [30:0] seed, input integer words);
        integer i;
        logic [30:0] reference_state;
        begin
            reference_state = seed;
            load_pattern(M1_MODE_PRBS31, '0, '0, seed);
            for (i = 0; i < words; i = i + 1) begin
                expect_and_advance({1'b0, reference_state}, (i == 0) || (i == 4));
                reference_state = reference_prbs31_next(reference_state);
            end
        end
    endtask

    task automatic run_mode_switches;
        begin
            load_pattern(M1_MODE_COUNTER, '0, 32'h0000_0042, 31'h1);
            expect_and_advance(32'h0000_0042, 1'b1);
            load_pattern(M1_MODE_FIXED, 32'hDEAD_BEEF, '0, 31'h1);
            expect_and_advance(32'hDEAD_BEEF, 1'b1);
            load_pattern(M1_MODE_IMPULSE, 32'h1357_9BDF, '0, 31'h1);
            expect_and_advance(32'h1357_9BDF, 1'b1);
            expect_and_advance(32'h0000_0000, 1'b0);
            load_pattern(M1_MODE_PRBS31, '0, '0, 31'h1234_5678);
            expect_and_advance(32'h1234_5678, 1'b1);
        end
    endtask

    task automatic run_prbs_kat;
        integer i;
        begin
            load_pattern(M1_MODE_PRBS31, '0, '0, 31'h1234_5678);
            for (i = 0; i < 8; i = i + 1)
                expect_and_advance(kat_word(i), i == 0);
        end
    endtask

    initial begin
        if (!$value$plusargs("M1_CASE=%s", case_id))
            $fatal(1, "M1_CASE plusarg is required");

        reset_dut();

        case (case_id)
            "TC17_ALL_PATTERN_SWITCHES": run_mode_switches();
            "TC18_FIXED_CODE":           run_fixed();
            "TC19_COUNTER":              run_counter();
            "TC20_IMPULSE":              run_impulse();
            "TC21_PRBS31":               run_prbs_reference(31'h0000_0001, 8);
            "TC46_PRBS31_KNOWN_ANSWER":  run_prbs_kat();
            default: $fatal(1, "Unknown M1-A case: %s", case_id);
        endcase

        pass_fd = $fopen("m1_test.pass", "w");
        if (pass_fd == 0)
            $fatal(1, "Unable to create M1-A PASS sentinel");
        $fdisplay(pass_fd, "CASE=%s RESULT=PASS", case_id);
        $fclose(pass_fd);
        $display("%s_PASS", case_id);
        $finish;
    end
endmodule
