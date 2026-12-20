`timescale 1ns/1ps

module tb_control_unit;

    reg  [3:0] instruction_opcode;
    wire [3:0] alu_control;
    wire       reg_write;
    wire       mem_read;
    wire       mem_write;
    wire       branch;
    wire       jump;
    wire       alu_src_immediate;
    wire       mem_to_reg;
    wire       opcode_valid;

    integer tests_run;
    integer tests_passed;
    integer tests_failed;

    control_unit dut (
        .instruction_opcode(instruction_opcode),
        .alu_control(alu_control),
        .reg_write(reg_write),
        .mem_read(mem_read),
        .mem_write(mem_write),
        .branch(branch),
        .jump(jump),
        .alu_src_immediate(alu_src_immediate),
        .mem_to_reg(mem_to_reg),
        .opcode_valid(opcode_valid)
    );

    task check_controls;
        input [8*24-1:0] test_name;
        input [3:0] expected_alu_control;
        input [7:0] expected_flags;
        reg [7:0] actual_flags;
        begin
            #1;
            actual_flags = {reg_write, mem_read, mem_write, branch, jump,
                            alu_src_immediate, mem_to_reg, opcode_valid};
            tests_run = tests_run + 1;
            if ((alu_control === expected_alu_control) &&
                (actual_flags === expected_flags)) begin
                tests_passed = tests_passed + 1;
                $display("PASS: %0s", test_name);
            end else begin
                tests_failed = tests_failed + 1;
                $display("FAIL: %0s (ALU expected=%b got=%b; flags expected=%b got=%b)",
                         test_name, expected_alu_control, alu_control,
                         expected_flags, actual_flags);
            end
        end
    endtask

    initial begin
        tests_run = 0;
        tests_passed = 0;
        tests_failed = 0;
        instruction_opcode = 4'b0000;

        // Flag order: reg_write, mem_read, mem_write, branch, jump,
        //             alu_src_immediate, mem_to_reg, opcode_valid.
        instruction_opcode = 4'b0000;
        check_controls("ADD controls", 4'b0000, 8'b10000001);
        instruction_opcode = 4'b0001;
        check_controls("SUB controls", 4'b0001, 8'b10000001);
        instruction_opcode = 4'b0010;
        check_controls("AND controls", 4'b0010, 8'b10000001);
        instruction_opcode = 4'b0011;
        check_controls("OR controls", 4'b0011, 8'b10000001);
        instruction_opcode = 4'b0100;
        check_controls("XOR controls", 4'b0100, 8'b10000001);
        instruction_opcode = 4'b0101;
        check_controls("NOT controls", 4'b0101, 8'b10000001);
        instruction_opcode = 4'b0110;
        check_controls("ADDI controls", 4'b0000, 8'b10000101);
        instruction_opcode = 4'b0111;
        check_controls("LD controls", 4'b0000, 8'b11000111);
        instruction_opcode = 4'b1000;
        check_controls("ST controls", 4'b0000, 8'b00100101);
        instruction_opcode = 4'b1001;
        check_controls("BEQ controls", 4'b0001, 8'b00010001);
        instruction_opcode = 4'b1010;
        check_controls("JMP controls", 4'b0110, 8'b00001001);

        instruction_opcode = 4'b1111;
        check_controls("Unsupported opcode has no side effects",
                       4'b0000, 8'b00000000);

        $display("\nControl unit test summary: %0d run, %0d passed, %0d failed.",
                 tests_run, tests_passed, tests_failed);
        if (tests_failed == 0)
            $display("OVERALL: PASS");
        else
            $display("OVERALL: FAIL");

        $finish;
    end

endmodule
