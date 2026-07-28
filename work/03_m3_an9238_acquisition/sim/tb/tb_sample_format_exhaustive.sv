`timescale 1ns/1ps

module tb_sample_format_exhaustive;
    logic [15:0] sample_i;
    logic format_signed_i;
    logic [15:0] sample_o;
    integer code;
    integer expected;

    sample_format dut (.*);

    initial begin
        format_signed_i = 1'b0;
        for (code = 0; code < 4096; code = code + 1) begin
            sample_i = {3'b000, 1'b0, code[11:0]};
            #1;
            if (sample_o !== sample_i)
                $fatal(1, "RAW mismatch code=%0h got=%0h", code, sample_o);
        end

        format_signed_i = 1'b1;
        for (code = 0; code < 4096; code = code + 1) begin
            sample_i = {3'b000, 1'b0, code[11:0]};
            expected = code - 2048;
            #1;
            if ($signed(sample_o) !== expected)
                $fatal(1, "SIGNED mismatch code=%0h got=%0d exp=%0d",
                       code, $signed(sample_o), expected);
        end

        sample_i = 16'h1abc;
        format_signed_i = 1'b0;
        #1;
        if (sample_o !== 16'h1abc)
            $fatal(1, "RAW container did not preserve OTR/container bits");

        $display("M3_SAMPLE_FORMAT_EXHAUSTIVE_PASS");
        $finish;
    end
endmodule
