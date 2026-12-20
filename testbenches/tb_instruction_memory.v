`timescale 1ns/1ps

module tb_instruction_memory;

    reg  [15:0] instruction_address;
    wire [15:0] instruction_memory_data;

    integer tests_run;
    integer tests_passed;
    integer tests_failed;

    instruction_memory #(
        .MEM_WORDS(16)
    ) dut (
        .instruction_address(instruction_address),
        .instruction_memory_data(instruction_memory_data)
    );

    task check_read;
        input [8*40-1:0] test_name;
        input [15:0] expected_instruction;
        begin
            #1;
            tests_run = tests_run + 1;
            if (instruction_memory_data === expected_instruction) begin
                tests_passed = tests_passed + 1;
                $display("PASS: %0s (address=%h instruction=%h)",
                         test_name, instruction_address, instruction_memory_data);
            end else begin
                tests_failed = tests_failed + 1;
                $display("FAIL: %0s (address=%h expected=%h got=%h)",
                         test_name, instruction_address, expected_instruction,
                         instruction_memory_data);
            end
        end
    endtask

    initial begin
        instruction_address = 16'h0000;
        tests_run = 0;
        tests_passed = 0;
        tests_failed = 0;

        // Byte addresses 0,2,4,... map to instruction word indices 0,1,2,...
        instruction_address = 16'h0000;
        check_read("Program word 0 at byte address 0", 16'h0298);
        instruction_address = 16'h0002;
        check_read("Program word 1 at byte address 2", 16'h687F);
        instruction_address = 16'h0004;
        check_read("Program word 2 at byte address 4", 16'h7A42);
        instruction_address = 16'h0006;
        check_read("Program word 3 at byte address 6", 16'h8A42);
        instruction_address = 16'h0008;
        check_read("Program word 4 at byte address 8", 16'h92BE);
        instruction_address = 16'h000A;
        check_read("Program word 5 at byte address 10", 16'hA000);

        // Bit 0 is ignored by the byte-address-to-word-index mapping.
        instruction_address = 16'h000B;
        check_read("Odd byte address maps to containing word", 16'hA000);

        // With 16 words configured, byte address 32 selects out-of-range word 16.
        instruction_address = 16'h0020;
        check_read("Out-of-range address returns zero", 16'h0000);

        $display("\nInstruction memory test summary: %0d run, %0d passed, %0d failed.",
                 tests_run, tests_passed, tests_failed);
        if (tests_failed == 0)
            $display("OVERALL: PASS");
        else
            $display("OVERALL: FAIL");

        $finish;
    end

endmodule
