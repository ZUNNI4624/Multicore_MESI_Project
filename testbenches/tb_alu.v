`timescale 1ns/1ps

module tb_alu;

    reg  [15:0] operand_a;
    reg  [15:0] operand_b;
    reg  [3:0]  alu_control;
    wire [15:0] result;
    wire        zero;

    integer tests_run;
    integer tests_passed;
    integer tests_failed;

    alu dut (
        .operand_a(operand_a),
        .operand_b(operand_b),
        .alu_control(alu_control),
        .result(result),
        .zero(zero)
    );

    task check_result;
        input [8*40-1:0] test_name;
        input [15:0] expected_result;
        input expected_zero;
        begin
            #1;
            tests_run = tests_run + 1;
            if ((result === expected_result) && (zero === expected_zero)) begin
                tests_passed = tests_passed + 1;
                $display("PASS: %0s (result=%h, zero=%b)", test_name, result, zero);
            end else begin
                tests_failed = tests_failed + 1;
                $display("FAIL: %0s (expected result=%h zero=%b, got result=%h zero=%b)",
                         test_name, expected_result, expected_zero, result, zero);
            end
        end
    endtask

    initial begin
        tests_run = 0;
        tests_passed = 0;
        tests_failed = 0;
        operand_a = 16'h0000;
        operand_b = 16'h0000;
        alu_control = 4'h0;

        // ADD, including ordinary arithmetic and 16-bit wraparound.
        operand_a = 16'h1234; operand_b = 16'h0102; alu_control = 4'b0000;
        check_result("ADD", 16'h1336, 1'b0);
        operand_a = 16'hFFFF; operand_b = 16'h0001;
        check_result("ADD wraparound", 16'h0000, 1'b1);

        // SUB with positive, negative (two's-complement), and zero results.
        operand_a = 16'h0009; operand_b = 16'h0004; alu_control = 4'b0001;
        check_result("SUB positive result", 16'h0005, 1'b0);
        operand_a = 16'h0004; operand_b = 16'h0009;
        check_result("SUB negative result", 16'hFFFB, 1'b0);
        operand_a = 16'h002A; operand_b = 16'h002A;
        check_result("SUB zero result", 16'h0000, 1'b1);
        operand_a = 16'h8000; operand_b = 16'h0001;
        check_result("SUB wraparound", 16'h7FFF, 1'b0);

        // Bitwise operations.
        operand_a = 16'hA5A5; operand_b = 16'h0FF0; alu_control = 4'b0010;
        check_result("AND", 16'h05A0, 1'b0);
        operand_a = 16'hA500; operand_b = 16'h005A; alu_control = 4'b0011;
        check_result("OR", 16'hA55A, 1'b0);
        operand_a = 16'hAAAA; operand_b = 16'hAAAA; alu_control = 4'b0100;
        check_result("XOR zero result", 16'h0000, 1'b1);
        operand_a = 16'h00F0; operand_b = 16'h0000; alu_control = 4'b0100;
        check_result("XOR", 16'h00F0, 1'b0);

        // Unary and pass-through operations.
        operand_a = 16'h0F0F; operand_b = 16'h0000; alu_control = 4'b0101;
        check_result("NOT operand_a", 16'hF0F0, 1'b0);
        operand_a = 16'hFFFF; operand_b = 16'h0000; alu_control = 4'b0101;
        check_result("NOT zero result", 16'h0000, 1'b1);
        operand_a = 16'h1234; operand_b = 16'hBEEF; alu_control = 4'b0110;
        check_result("Pass operand_b", 16'hBEEF, 1'b0);
        operand_a = 16'h1234; operand_b = 16'h0000;
        check_result("Pass operand_b zero result", 16'h0000, 1'b1);

        // Every other control code returns zero.
        operand_a = 16'hFFFF; operand_b = 16'hFFFF; alu_control = 4'b0111;
        check_result("Unsupported control 0111", 16'h0000, 1'b1);
        alu_control = 4'b1000;
        check_result("Unsupported control 1000", 16'h0000, 1'b1);
        alu_control = 4'b1111;
        check_result("Unsupported control 1111", 16'h0000, 1'b1);

        $display("\nALU test summary: %0d run, %0d passed, %0d failed.",
                 tests_run, tests_passed, tests_failed);
        if (tests_failed == 0)
            $display("OVERALL: PASS");
        else
            $display("OVERALL: FAIL");

        $finish;
    end

endmodule
