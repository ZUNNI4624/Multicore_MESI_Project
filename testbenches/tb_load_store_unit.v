`timescale 1ns/1ps

module tb_load_store_unit;

    reg clk;
    reg reset;
    reg start;
    reg mem_read;
    reg mem_write;
    reg [15:0] base_address;
    reg [15:0] sign_extended_immediate;
    reg [15:0] store_data;
    reg memory_ready;
    reg [15:0] memory_read_data;

    wire [15:0] effective_address;
    wire [15:0] memory_address;
    wire memory_read_enable;
    wire memory_write_enable;
    wire [15:0] memory_write_data;
    wire [15:0] load_data;
    wire busy;
    wire done;

    integer tests_run;
    integer tests_passed;
    integer tests_failed;

    load_store_unit dut (
        .clk(clk),
        .reset(reset),
        .start(start),
        .mem_read(mem_read),
        .mem_write(mem_write),
        .base_address(base_address),
        .sign_extended_immediate(sign_extended_immediate),
        .store_data(store_data),
        .memory_ready(memory_ready),
        .memory_read_data(memory_read_data),
        .effective_address(effective_address),
        .memory_address(memory_address),
        .memory_read_enable(memory_read_enable),
        .memory_write_enable(memory_write_enable),
        .memory_write_data(memory_write_data),
        .load_data(load_data),
        .busy(busy),
        .done(done)
    );

    always #5 clk = ~clk;

    task check_state;
        input [8*40-1:0] test_name;
        input expected_busy;
        input expected_read_enable;
        input expected_write_enable;
        input [15:0] expected_memory_address;
        input [15:0] expected_write_data;
        input [15:0] expected_load_data;
        input expected_done;
        begin
            tests_run = tests_run + 1;
            if ((busy === expected_busy) &&
                (memory_read_enable === expected_read_enable) &&
                (memory_write_enable === expected_write_enable) &&
                (memory_address === expected_memory_address) &&
                (memory_write_data === expected_write_data) &&
                (load_data === expected_load_data) &&
                (done === expected_done)) begin
                tests_passed = tests_passed + 1;
                $display("PASS: %0s", test_name);
            end else begin
                tests_failed = tests_failed + 1;
                $display("FAIL: %0s", test_name);
                $display("  busy=%b rd_en=%b wr_en=%b addr=%h wdata=%h rdata=%h done=%b",
                         busy, memory_read_enable, memory_write_enable,
                         memory_address, memory_write_data, load_data, done);
            end
        end
    endtask

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        start = 1'b0;
        mem_read = 1'b0;
        mem_write = 1'b0;
        base_address = 16'h0000;
        sign_extended_immediate = 16'h0000;
        store_data = 16'h0000;
        memory_ready = 1'b0;
        memory_read_data = 16'h0000;
        tests_run = 0;
        tests_passed = 0;
        tests_failed = 0;

        @(posedge clk);
        #1;
        check_state("Reset state", 1'b0, 1'b0, 1'b0,
                    16'h0000, 16'h0000, 16'h0000, 1'b0);

        // LD: effective address is base + signed immediate.
        @(negedge clk);
        reset = 1'b0;
        start = 1'b1;
        mem_read = 1'b1;
        base_address = 16'h1000;
        sign_extended_immediate = 16'h0006;
        @(posedge clk);
        #1;
        if (effective_address !== 16'h1006) begin
            tests_run = tests_run + 1;
            tests_failed = tests_failed + 1;
            $display("FAIL: LD positive effective address (expected=1006 got=%h)",
                     effective_address);
        end else begin
            tests_run = tests_run + 1;
            tests_passed = tests_passed + 1;
            $display("PASS: LD positive effective address");
        end
        check_state("LD request asserted", 1'b1, 1'b1, 1'b0,
                    16'h1006, 16'h0000, 16'h0000, 1'b0);

        // Deassert start and wait: the read request and latched address persist.
        @(negedge clk);
        start = 1'b0;
        base_address = 16'h2222;
        sign_extended_immediate = 16'h1111;
        repeat (2) begin
            @(posedge clk);
            #1;
            check_state("LD waits with request held", 1'b1, 1'b1, 1'b0,
                        16'h1006, 16'h0000, 16'h0000, 1'b0);
        end

        // Ready completes the load and captures the returned value.
        @(negedge clk);
        memory_read_data = 16'hCAFE;
        memory_ready = 1'b1;
        @(posedge clk);
        #1;
        check_state("LD completion captures read data", 1'b0, 1'b0, 1'b0,
                    16'h1006, 16'h0000, 16'hCAFE, 1'b1);

        @(negedge clk);
        memory_ready = 1'b0;
        mem_read = 1'b0;
        @(posedge clk);
        #1;
        check_state("Load done pulse clears", 1'b0, 1'b0, 1'b0,
                    16'h1006, 16'h0000, 16'hCAFE, 1'b0);

        // ST: negative offset is already sign-extended by the decoder.
        @(negedge clk);
        start = 1'b1;
        mem_write = 1'b1;
        base_address = 16'h0100;
        sign_extended_immediate = 16'hFFFC; // -4
        store_data = 16'hBEEF;
        @(posedge clk);
        #1;
        if (effective_address !== 16'h00FC) begin
            tests_run = tests_run + 1;
            tests_failed = tests_failed + 1;
            $display("FAIL: ST negative effective address (expected=00fc got=%h)",
                     effective_address);
        end else begin
            tests_run = tests_run + 1;
            tests_passed = tests_passed + 1;
            $display("PASS: ST negative effective address");
        end
        check_state("ST request and source data", 1'b1, 1'b0, 1'b1,
                    16'h00FC, 16'hBEEF, 16'hCAFE, 1'b0);

        @(negedge clk);
        start = 1'b0;
        store_data = 16'h0000;
        repeat (2) begin
            @(posedge clk);
            #1;
            check_state("ST waits with request held", 1'b1, 1'b0, 1'b1,
                        16'h00FC, 16'hBEEF, 16'hCAFE, 1'b0);
        end

        @(negedge clk);
        memory_ready = 1'b1;
        @(posedge clk);
        #1;
        check_state("ST completes when memory is ready", 1'b0, 1'b0, 1'b0,
                    16'h00FC, 16'hBEEF, 16'hCAFE, 1'b1);

        $display("\nLoad/store unit test summary: %0d run, %0d passed, %0d failed.",
                 tests_run, tests_passed, tests_failed);
        if (tests_failed == 0)
            $display("OVERALL: PASS");
        else
            $display("OVERALL: FAIL");

        $finish;
    end

endmodule
