`timescale 1ns/1ps

module tb_instruction_decoder;

    reg  [15:0] instruction;
    wire [3:0]  opcode;
    wire [2:0]  rd;
    wire [2:0]  rs1;
    wire [2:0]  rs2;
    wire [5:0]  immediate;
    wire [15:0] sign_extended_immediate;
    wire [11:0] jump_target;
    wire [1:0]  instruction_format;
    wire        instruction_valid;

    integer tests_run;
    integer tests_passed;
    integer tests_failed;

    instruction_decoder dut (
        .instruction(instruction),
        .opcode(opcode),
        .rd(rd),
        .rs1(rs1),
        .rs2(rs2),
        .immediate(immediate),
        .sign_extended_immediate(sign_extended_immediate),
        .jump_target(jump_target),
        .instruction_format(instruction_format),
        .instruction_valid(instruction_valid)
    );

    task check_decode;
        input [8*32-1:0] test_name;
        input [3:0] expected_opcode;
        input [1:0] expected_format;
        input [2:0] expected_rd;
        input [2:0] expected_rs1;
        input [2:0] expected_rs2;
        input [5:0] expected_immediate;
        input [15:0] expected_sign_extended_immediate;
        input [11:0] expected_jump_target;
        input expected_valid;
        begin
            #1;
            tests_run = tests_run + 1;
            if ((opcode === expected_opcode) &&
                (instruction_format === expected_format) &&
                (rd === expected_rd) &&
                (rs1 === expected_rs1) &&
                (rs2 === expected_rs2) &&
                (immediate === expected_immediate) &&
                (sign_extended_immediate === expected_sign_extended_immediate) &&
                (jump_target === expected_jump_target) &&
                (instruction_valid === expected_valid)) begin
                tests_passed = tests_passed + 1;
                $display("PASS: %0s", test_name);
            end else begin
                tests_failed = tests_failed + 1;
                $display("FAIL: %0s", test_name);
                $display("  opcode=%h format=%b rd=%0d rs1=%0d rs2=%0d", 
                         opcode, instruction_format, rd, rs1, rs2);
                $display("  immediate=%b sign_ext=%h target=%h valid=%b",
                         immediate, sign_extended_immediate, jump_target,
                         instruction_valid);
            end
        end
    endtask

    initial begin
        instruction = 16'h0000;
        tests_run = 0;
        tests_passed = 0;
        tests_failed = 0;

        // R format: opcode, rd, rs1, rs2, then 3 reserved bits.
        instruction = {4'b0000, 3'd1, 3'd2, 3'd3, 3'b000};
        check_decode("ADD R-format", 4'h0, 2'b00, 3'd1, 3'd2, 3'd3,
                     6'd0, 16'h0000, 12'h000, 1'b1);
        instruction = {4'b0001, 3'd4, 3'd5, 3'd6, 3'b000};
        check_decode("SUB R-format", 4'h1, 2'b00, 3'd4, 3'd5, 3'd6,
                     6'd0, 16'h0000, 12'h000, 1'b1);
        instruction = {4'b0010, 3'd7, 3'd1, 3'd2, 3'b000};
        check_decode("AND R-format", 4'h2, 2'b00, 3'd7, 3'd1, 3'd2,
                     6'd0, 16'h0000, 12'h000, 1'b1);
        instruction = {4'b0011, 3'd2, 3'd3, 3'd4, 3'b000};
        check_decode("OR R-format", 4'h3, 2'b00, 3'd2, 3'd3, 3'd4,
                     6'd0, 16'h0000, 12'h000, 1'b1);
        instruction = {4'b0100, 3'd3, 3'd4, 3'd5, 3'b000};
        check_decode("XOR R-format", 4'h4, 2'b00, 3'd3, 3'd4, 3'd5,
                     6'd0, 16'h0000, 12'h000, 1'b1);
        instruction = {4'b0101, 3'd6, 3'd7, 3'd0, 3'b000};
        check_decode("NOT R-format", 4'h5, 2'b00, 3'd6, 3'd7, 3'd0,
                     6'd0, 16'h0000, 12'h000, 1'b1);

        // I format: ADDI and LD place their destination in [11:9].
        instruction = {4'b0110, 3'd2, 3'd4, 6'b010101};
        check_decode("ADDI positive immediate", 4'h6, 2'b01, 3'd2, 3'd4, 3'd0,
                     6'b010101, 16'h0015, 12'h000, 1'b1);
        instruction = {4'b0111, 3'd5, 3'd1, 6'b111110};
        check_decode("LD sign-extended immediate", 4'h7, 2'b01, 3'd5, 3'd1, 3'd0,
                     6'b111110, 16'hFFFE, 12'h000, 1'b1);

        // ST maps [11:9] to rs2 (the store data source), not rd.
        instruction = {4'b1000, 3'd6, 3'd3, 6'b000101};
        check_decode("ST source, base, and offset", 4'h8, 2'b01, 3'd0, 3'd3, 3'd6,
                     6'b000101, 16'h0005, 12'h000, 1'b1);

        // B format: branch operands followed by a signed displacement.
        instruction = {4'b1001, 3'd3, 3'd5, 6'b111001};
        check_decode("BEQ negative displacement", 4'h9, 2'b10, 3'd0, 3'd3, 3'd5,
                     6'b111001, 16'hFFF9, 12'h000, 1'b1);

        // J format: the low twelve bits are the target field.
        instruction = {4'b1010, 12'hABC};
        check_decode("JMP target", 4'hA, 2'b11, 3'd0, 3'd0, 3'd0,
                     6'd0, 16'h0000, 12'hABC, 1'b1);

        instruction = {4'b1111, 12'hFFF};
        check_decode("Unsupported opcode", 4'hF, 2'b00, 3'd0, 3'd0, 3'd0,
                     6'd0, 16'h0000, 12'h000, 1'b0);

        $display("\nInstruction decoder test summary: %0d run, %0d passed, %0d failed.",
                 tests_run, tests_passed, tests_failed);
        if (tests_failed == 0)
            $display("OVERALL: PASS");
        else
            $display("OVERALL: FAIL");

        $finish;
    end

endmodule
