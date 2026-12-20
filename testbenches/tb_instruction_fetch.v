`timescale 1ns/1ps

module tb_instruction_fetch;

    reg clk;
    reg reset;
    reg enable;
    reg branch_enable;
    reg branch_condition_met;
    reg [15:0] branch_offset;
    reg jump_enable;
    reg [11:0] jump_target;
    wire [15:0] pc;
    wire [15:0] instruction_address;
    wire [15:0] instruction;
    wire [15:0] instruction_memory_data;

    reg [15:0] instruction_memory [0:255];
    integer index;
    integer tests_run;
    integer tests_passed;
    integer tests_failed;

    instruction_fetch dut (
        .clk(clk),
        .reset(reset),
        .enable(enable),
        .branch_enable(branch_enable),
        .branch_condition_met(branch_condition_met),
        .branch_offset(branch_offset),
        .jump_enable(jump_enable),
        .jump_target(jump_target),
        .instruction_memory_data(instruction_memory_data),
        .pc(pc),
        .instruction_address(instruction_address),
        .instruction(instruction)
    );

    // Test instruction memory: byte address bits [8:1] select a word.
    assign instruction_memory_data = instruction_memory[instruction_address[8:1]];

    always #5 clk = ~clk;

    task check_fetch_state;
        input [8*40-1:0] test_name;
        input [15:0] expected_pc;
        input [15:0] expected_instruction;
        begin
            tests_run = tests_run + 1;
            if ((pc === expected_pc) &&
                (instruction_address === expected_pc) &&
                (instruction === expected_instruction)) begin
                tests_passed = tests_passed + 1;
                $display("PASS: %0s (PC=%h, instruction=%h)",
                         test_name, pc, instruction);
            end else begin
                tests_failed = tests_failed + 1;
                $display("FAIL: %0s (expected PC=%h instruction=%h, got PC=%h address=%h instruction=%h)",
                         test_name, expected_pc, expected_instruction,
                         pc, instruction_address, instruction);
            end
        end
    endtask

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        enable = 1'b0;
        branch_enable = 1'b0;
        branch_condition_met = 1'b0;
        branch_offset = 16'h0000;
        jump_enable = 1'b0;
        jump_target = 12'h000;
        tests_run = 0;
        tests_passed = 0;
        tests_failed = 0;

        for (index = 0; index < 256; index = index + 1)
            instruction_memory[index] = 16'h6000 + index;

        // Synchronous reset sets the initial PC to RESET_PC (default zero).
        @(posedge clk);
        #1;
        check_fetch_state("Reset to initial PC", 16'h0000, 16'h6000);

        // Sequential execution advances by one 16-bit instruction (2 bytes).
        @(negedge clk);
        reset = 1'b0;
        enable = 1'b1;
        @(posedge clk);
        #1;
        check_fetch_state("Sequential increment to PC+2", 16'h0002, 16'h6001);

        @(posedge clk);
        #1;
        check_fetch_state("Second sequential increment", 16'h0004, 16'h6002);

        // A stall holds the PC even with branch and jump inputs asserted.
        @(negedge clk);
        enable = 1'b0;
        branch_enable = 1'b1;
        branch_condition_met = 1'b1;
        branch_offset = 16'h0003;
        jump_enable = 1'b1;
        jump_target = 12'h123;
        @(posedge clk);
        #1;
        check_fetch_state("Stall holds PC", 16'h0004, 16'h6002);

        // Jump has priority over a simultaneously taken branch when enabled.
        @(negedge clk);
        enable = 1'b1;
        @(posedge clk);
        #1;
        check_fetch_state("Jump target and priority", 16'h0246, 16'h6023);

        // Reset the PC and test a taken branch: PC+2 + (3 words * 2 bytes).
        @(negedge clk);
        reset = 1'b1;
        enable = 1'b0;
        branch_enable = 1'b0;
        branch_condition_met = 1'b0;
        jump_enable = 1'b0;
        @(posedge clk);
        #1;
        check_fetch_state("Reset before branch test", 16'h0000, 16'h6000);

        @(negedge clk);
        reset = 1'b0;
        enable = 1'b1;
        branch_enable = 1'b1;
        branch_condition_met = 1'b1;
        branch_offset = 16'h0003;
        @(posedge clk);
        #1;
        check_fetch_state("Taken branch target", 16'h0008, 16'h6004);

        // A branch whose condition is false continues sequentially.
        @(negedge clk);
        branch_condition_met = 1'b0;
        @(posedge clk);
        #1;
        check_fetch_state("Not-taken branch increments", 16'h000A, 16'h6005);

        $display("\nInstruction fetch test summary: %0d run, %0d passed, %0d failed.",
                 tests_run, tests_passed, tests_failed);
        if (tests_failed == 0)
            $display("OVERALL: PASS");
        else
            $display("OVERALL: FAIL");

        $finish;
    end

endmodule
