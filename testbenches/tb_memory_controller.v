`timescale 1ns/1ps

module tb_memory_controller;

    reg clk;
    reg reset;

    reg c0_valid;
    wire c0_ready;
    reg c0_write;
    reg [15:0] c0_address;
    reg [15:0] c0_wdata;
    wire c0_rsp_valid;
    reg c0_rsp_ready;
    wire [15:0] c0_rdata;

    reg c1_valid;
    wire c1_ready;
    reg c1_write;
    reg [15:0] c1_address;
    reg [15:0] c1_wdata;
    wire c1_rsp_valid;
    reg c1_rsp_ready;
    wire [15:0] c1_rdata;

    reg wb_valid;
    wire wb_ready;
    reg [15:0] wb_address;
    reg [15:0] wb_data;
    wire wb_rsp_valid;
    reg wb_rsp_ready;
    wire [31:0] memory_read_count;
    wire [31:0] memory_write_count;
    wire [31:0] memory_transaction_count;

    integer tests_run;
    integer tests_passed;
    integer tests_failed;
    integer accept_count0;
    integer accept_count1;
    integer accept_count_bus;
    integer selected_order [0:2];
    integer i;
    integer accepted_client;
    integer cycle_count;
    reg accepted;
    reg [15:0] held_data;

    memory_controller #(
        .MEM_WORDS(32),
        .RESPONSE_LATENCY(3)
    ) dut (
        .clk(clk), .reset(reset),
        .cache0_request_valid(c0_valid), .cache0_request_ready(c0_ready),
        .cache0_request_write(c0_write), .cache0_address(c0_address),
        .cache0_write_data(c0_wdata), .cache0_response_valid(c0_rsp_valid),
        .cache0_response_ready(c0_rsp_ready), .cache0_read_data(c0_rdata),
        .cache1_request_valid(c1_valid), .cache1_request_ready(c1_ready),
        .cache1_request_write(c1_write), .cache1_address(c1_address),
        .cache1_write_data(c1_wdata), .cache1_response_valid(c1_rsp_valid),
        .cache1_response_ready(c1_rsp_ready), .cache1_read_data(c1_rdata),
        .writeback_valid(wb_valid), .writeback_ready(wb_ready),
        .writeback_address(wb_address), .writeback_data(wb_data),
        .writeback_response_valid(wb_rsp_valid),
        .writeback_response_ready(wb_rsp_ready),
        .memory_read_count(memory_read_count),
        .memory_write_count(memory_write_count),
        .memory_transaction_count(memory_transaction_count)
    );

    always #5 clk = ~clk;

    always @(posedge clk) begin
        if (reset) begin
            accept_count0 <= 0;
            accept_count1 <= 0;
            accept_count_bus <= 0;
        end else begin
            if (c0_valid && c0_ready)
                accept_count0 <= accept_count0 + 1;
            if (c1_valid && c1_ready)
                accept_count1 <= accept_count1 + 1;
            if (wb_valid && wb_ready)
                accept_count_bus <= accept_count_bus + 1;
        end
    end

    task check_bit;
        input [8*64-1:0] name;
        input actual_value;
        input expected_value;
        begin
            tests_run = tests_run + 1;
            if (actual_value === expected_value) begin
                tests_passed = tests_passed + 1;
                $display("PASS: %0s", name);
            end else begin
                tests_failed = tests_failed + 1;
                $display("FAIL: %0s (expected=%b got=%b)",
                         name, expected_value, actual_value);
            end
        end
    endtask

    task check_word;
        input [8*64-1:0] name;
        input [15:0] actual_value;
        input [15:0] expected_value;
        begin
            tests_run = tests_run + 1;
            if (actual_value === expected_value) begin
                tests_passed = tests_passed + 1;
                $display("PASS: %0s (value=%h)", name, actual_value);
            end else begin
                tests_failed = tests_failed + 1;
                $display("FAIL: %0s (expected=%h got=%h)",
                         name, expected_value, actual_value);
            end
        end
    endtask

    task cache_transaction;
        input integer cache_id;
        input write_request;
        input [15:0] address;
        input [15:0] write_data;
        input [15:0] expected_data;
        input hold_response;
        reg response_seen;
        begin
            @(negedge clk);
            if (cache_id == 0) begin
                c0_valid = 1'b1;
                c0_write = write_request;
                c0_address = address;
                c0_wdata = write_data;
            end else begin
                c1_valid = 1'b1;
                c1_write = write_request;
                c1_address = address;
                c1_wdata = write_data;
            end

            accepted = 1'b0;
            while (!accepted) begin
                @(posedge clk);
                if ((cache_id == 0 && c0_ready) ||
                    (cache_id == 1 && c1_ready))
                    accepted = 1'b1;
            end
            @(negedge clk);
            if (cache_id == 0)
                c0_valid = 1'b0;
            else
                c1_valid = 1'b0;

            response_seen = 1'b0;
            while (!response_seen) begin
                @(negedge clk);
                response_seen = cache_id == 0 ? c0_rsp_valid : c1_rsp_valid;
            end
            #1;
            check_bit("Response routed only to original cache",
                      cache_id == 0 ? c1_rsp_valid : c0_rsp_valid, 1'b0);
            check_word("Cache receives correct memory result",
                       cache_id == 0 ? c0_rdata : c1_rdata, expected_data);

            if (hold_response) begin
                held_data = cache_id == 0 ? c0_rdata : c1_rdata;
                repeat (3) begin
                    @(negedge clk);
                    check_bit("Cache response held under backpressure",
                              cache_id == 0 ? c0_rsp_valid : c1_rsp_valid, 1'b1);
                    check_word("Cache response data remains stable",
                               cache_id == 0 ? c0_rdata : c1_rdata, held_data);
                    check_bit("Other clients are not granted during response stall",
                              c0_ready || c1_ready || wb_ready, 1'b0);
                end
            end

            @(negedge clk);
            if (cache_id == 0)
                c0_rsp_ready = 1'b1;
            else
                c1_rsp_ready = 1'b1;
            @(posedge clk);
            #1;
            @(negedge clk);
            c0_rsp_ready = 1'b0;
            c1_rsp_ready = 1'b0;
        end
    endtask

    task bus_writeback_transaction;
        input [15:0] address;
        input [15:0] data;
        input hold_response;
        reg response_seen;
        begin
            @(negedge clk);
            wb_valid = 1'b1;
            wb_address = address;
            wb_data = data;
            accepted = 1'b0;
            while (!accepted) begin
                @(posedge clk);
                if (wb_ready)
                    accepted = 1'b1;
            end
            @(negedge clk);
            wb_valid = 1'b0;

            response_seen = 1'b0;
            while (!response_seen) begin
                @(negedge clk);
                response_seen = wb_rsp_valid;
            end
            check_bit("Bus writeback has no cache response valid",
                      c0_rsp_valid || c1_rsp_valid, 1'b0);
            check_bit("Backing store contains writeback before completion",
                      dut.backing_memory.memory[address[15:1]] == data, 1'b1);

            if (hold_response) begin
                repeat (3) begin
                    @(negedge clk);
                    check_bit("Bus completion held until accepted", wb_rsp_valid, 1'b1);
                    check_bit("No other requester accepted during bus backpressure",
                              c0_ready || c1_ready || wb_ready, 1'b0);
                end
            end

            @(negedge clk);
            wb_rsp_ready = 1'b1;
            @(posedge clk);
            #1;
            @(negedge clk);
            wb_rsp_ready = 1'b0;
        end
    endtask

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        c0_valid = 1'b0;
        c0_write = 1'b0;
        c0_address = 16'h0000;
        c0_wdata = 16'h0000;
        c0_rsp_ready = 1'b0;
        c1_valid = 1'b0;
        c1_write = 1'b0;
        c1_address = 16'h0000;
        c1_wdata = 16'h0000;
        c1_rsp_ready = 1'b0;
        wb_valid = 1'b0;
        wb_address = 16'h0000;
        wb_data = 16'h0000;
        wb_rsp_ready = 1'b0;
        tests_run = 0;
        tests_passed = 0;
        tests_failed = 0;

        repeat (2) @(posedge clk);
        @(negedge clk);
        reset = 1'b0;

        cache_transaction(0, 1'b1, 16'h0002, 16'h1234, 16'h0000, 1'b0);
        cache_transaction(0, 1'b0, 16'h0002, 16'h0000, 16'h1234, 1'b1);
        cache_transaction(1, 1'b1, 16'h0004, 16'h5678, 16'h0000, 1'b0);
        cache_transaction(1, 1'b0, 16'h0004, 16'h0000, 16'h5678, 1'b0);
        bus_writeback_transaction(16'h0006, 16'hCAFE, 1'b1);
        cache_transaction(0, 1'b0, 16'h0006, 16'h0000, 16'hCAFE, 1'b0);

        check_word("Cache 0 write reached backing memory",
                   dut.backing_memory.memory[1], 16'h1234);
        check_word("Cache 1 write reached backing memory",
                   dut.backing_memory.memory[2], 16'h5678);
        check_word("Bus dirty writeback reached backing memory",
                   dut.backing_memory.memory[3], 16'hCAFE);
        check_word("Completed reads counted accurately", memory_read_count[15:0], 16'd3);
        check_word("Completed writes counted accurately", memory_write_count[15:0], 16'd3);
        check_word("Completed total transactions counted accurately",
                   memory_transaction_count[15:0], 16'd6);

        // Reset controller arbitration state, then hold one request from each
        // source. The acceptance order must follow the rotating 0,1,bus turn.
        @(negedge clk);
        reset = 1'b1;
        @(posedge clk);
        #1;
        @(negedge clk);
        reset = 1'b0;
        c0_valid = 1'b1;
        c0_write = 1'b1;
        c0_address = 16'h0010;
        c0_wdata = 16'hA000;
        c1_valid = 1'b1;
        c1_write = 1'b1;
        c1_address = 16'h0012;
        c1_wdata = 16'hA111;
        wb_valid = 1'b1;
        wb_address = 16'h0014;
        wb_data = 16'hA222;

        for (i = 0; i < 3; i = i + 1) begin
            accepted_client = -1;
            while (accepted_client < 0) begin
                @(posedge clk);
                if (c0_ready)
                    accepted_client = 0;
                else if (c1_ready)
                    accepted_client = 1;
                else if (wb_ready)
                    accepted_client = 2;
            end
            selected_order[i] = accepted_client;
            @(negedge clk);
            case (accepted_client)
                0: c0_valid = 1'b0;
                1: c1_valid = 1'b0;
                2: wb_valid = 1'b0;
            endcase

            // Consume each response to release the one-transaction slot.
            cycle_count = 0;
            while (!(c0_rsp_valid || c1_rsp_valid || wb_rsp_valid) &&
                   cycle_count < 100) begin
                @(negedge clk);
                cycle_count = cycle_count + 1;
            end
            if (accepted_client == 0)
                c0_rsp_ready = 1'b1;
            else if (accepted_client == 1)
                c1_rsp_ready = 1'b1;
            else
                wb_rsp_ready = 1'b1;
            @(posedge clk);
            #1;
            @(negedge clk);
            c0_rsp_ready = 1'b0;
            c1_rsp_ready = 1'b0;
            wb_rsp_ready = 1'b0;
        end

        check_bit("First simultaneous grant follows round-robin cache 0",
                  selected_order[0] == 0, 1'b1);
        check_bit("Second simultaneous grant follows round-robin cache 1",
                  selected_order[1] == 1, 1'b1);
        check_bit("Third simultaneous grant serves bus writeback",
                  selected_order[2] == 2, 1'b1);
        check_bit("Cache 0 queued request accepted exactly once",
                  accept_count0 == 1, 1'b1);
        check_bit("Cache 1 queued request accepted exactly once",
                  accept_count1 == 1, 1'b1);
        check_bit("Bus writeback queued request accepted exactly once",
                  accept_count_bus == 1, 1'b1);
        check_word("Post-reset memory reads counted", memory_read_count[15:0], 16'd0);
        check_word("Post-reset memory writes counted", memory_write_count[15:0], 16'd3);
        check_word("Post-reset total memory transactions counted",
                   memory_transaction_count[15:0], 16'd3);

        $display("\nMemory controller test summary: %0d run, %0d passed, %0d failed.",
                 tests_run, tests_passed, tests_failed);
        if (tests_failed == 0)
            $display("OVERALL: PASS");
        else
            $display("OVERALL: FAIL");
        $finish;
    end

endmodule
