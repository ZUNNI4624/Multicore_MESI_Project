`timescale 1ns/1ps

module tb_register_file;

    reg         clk;
    reg         reset;
    reg  [2:0]  read_addr_a;
    reg  [2:0]  read_addr_b;
    wire [15:0] read_data_a;
    wire [15:0] read_data_b;
    reg         write_enable;
    reg  [2:0]  write_addr;
    reg  [15:0] write_data;

    integer tests_run;
    integer tests_passed;
    integer tests_failed;

    register_file dut (
        .clk(clk),
        .reset(reset),
        .read_addr_a(read_addr_a),
        .read_addr_b(read_addr_b),
        .read_data_a(read_data_a),
        .read_data_b(read_data_b),
        .write_enable(write_enable),
        .write_addr(write_addr),
        .write_data(write_data)
    );

    always #5 clk = ~clk;

    task check_both_reads;
        input [8*40-1:0] test_name;
        input [15:0] expected_a;
        input [15:0] expected_b;
        begin
            #1;
            tests_run = tests_run + 1;
            if ((read_data_a === expected_a) && (read_data_b === expected_b)) begin
                tests_passed = tests_passed + 1;
                $display("PASS: %0s (A=%h, B=%h)", test_name, read_data_a, read_data_b);
            end else begin
                tests_failed = tests_failed + 1;
                $display("FAIL: %0s (expected A=%h B=%h, got A=%h B=%h)",
                         test_name, expected_a, expected_b, read_data_a, read_data_b);
            end
        end
    endtask

    task write_register;
        input [2:0] address;
        input [15:0] value;
        begin
            @(negedge clk);
            write_addr = address;
            write_data = value;
            write_enable = 1'b1;
            @(posedge clk);
            #1;
            write_enable = 1'b0;
        end
    endtask

    initial begin
        clk = 1'b0;
        reset = 1'b0;
        read_addr_a = 3'b000;
        read_addr_b = 3'b000;
        write_enable = 1'b0;
        write_addr = 3'b000;
        write_data = 16'h0000;
        tests_run = 0;
        tests_passed = 0;
        tests_failed = 0;

        // Reset clears all writable registers; R0 is zero by definition.
        @(negedge clk);
        reset = 1'b1;
        @(posedge clk);
        #1;
        reset = 1'b0;
        read_addr_a = 3'd1; read_addr_b = 3'd7;
        check_both_reads("Reset clears registers", 16'h0000, 16'h0000);

        // Write and asynchronously read a register on each port.
        write_register(3'd1, 16'h1234);
        read_addr_a = 3'd1; read_addr_b = 3'd1;
        check_both_reads("Read written R1 on both ports", 16'h1234, 16'h1234);

        write_register(3'd7, 16'hABCD);
        read_addr_a = 3'd7; read_addr_b = 3'd1;
        check_both_reads("Simultaneous reads of R7 and R1", 16'hABCD, 16'h1234);

        // Writing is synchronous and requires write_enable.
        @(negedge clk);
        write_addr = 3'd2;
        write_data = 16'h5678;
        write_enable = 1'b0;
        #1;
        read_addr_a = 3'd2; read_addr_b = 3'd0;
        check_both_reads("Disabled write does not update R2", 16'h0000, 16'h0000);

        // R0 must remain zero even when a write targets it.
        write_register(3'd0, 16'hFFFF);
        read_addr_a = 3'd0; read_addr_b = 3'd0;
        check_both_reads("Write to R0 is ignored", 16'h0000, 16'h0000);

        // Reset again after registers contain nonzero values.
        write_register(3'd3, 16'hCAFE);
        @(negedge clk);
        reset = 1'b1;
        @(posedge clk);
        #1;
        reset = 1'b0;
        read_addr_a = 3'd1; read_addr_b = 3'd7;
        check_both_reads("Reset clears previously written values", 16'h0000, 16'h0000);
        read_addr_a = 3'd3; read_addr_b = 3'd0;
        check_both_reads("Reset clears R3 and R0 remains zero", 16'h0000, 16'h0000);

        $display("\nRegister file test summary: %0d run, %0d passed, %0d failed.",
                 tests_run, tests_passed, tests_failed);
        if (tests_failed == 0)
            $display("OVERALL: PASS");
        else
            $display("OVERALL: FAIL");

        $finish;
    end

endmodule
