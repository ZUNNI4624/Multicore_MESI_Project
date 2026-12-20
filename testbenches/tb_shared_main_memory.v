`timescale 1ns/1ps

module tb_shared_main_memory;

    reg clk;
    reg reset;

    reg request_valid0;
    wire request_ready0;
    reg request_write0;
    reg [15:0] request_address0;
    reg [15:0] request_write_data0;
    wire response_valid0;
    reg response_ready0;
    wire [15:0] response_read_data0;

    reg request_valid1;
    wire request_ready1;
    reg request_write1;
    reg [15:0] request_address1;
    reg [15:0] request_write_data1;
    wire response_valid1;
    reg response_ready1;
    wire [15:0] response_read_data1;

    integer test_count;
    integer passed_count;
    integer failed_count;
    integer first_port;
    integer second_port;
    integer i;
    reg accepted;

    shared_main_memory #(
        .MEM_WORDS(16),
        .RESPONSE_LATENCY(2)
    ) dut (
        .clk(clk),
        .reset(reset),
        .request_valid0(request_valid0),
        .request_ready0(request_ready0),
        .request_write0(request_write0),
        .request_address0(request_address0),
        .request_write_data0(request_write_data0),
        .response_valid0(response_valid0),
        .response_ready0(response_ready0),
        .response_read_data0(response_read_data0),
        .request_valid1(request_valid1),
        .request_ready1(request_ready1),
        .request_write1(request_write1),
        .request_address1(request_address1),
        .request_write_data1(request_write_data1),
        .response_valid1(response_valid1),
        .response_ready1(response_ready1),
        .response_read_data1(response_read_data1)
    );

    always #5 clk = ~clk;

    task check_condition;
        input [8*48-1:0] test_name;
        input actual_value;
        input expected_value;
        begin
            test_count = test_count + 1;
            if (actual_value === expected_value) begin
                passed_count = passed_count + 1;
                $display("PASS: %0s", test_name);
            end else begin
                failed_count = failed_count + 1;
                $display("FAIL: %0s (expected=%b got=%b)",
                         test_name, expected_value, actual_value);
            end
        end
    endtask

    task check_word;
        input [8*48-1:0] test_name;
        input [15:0] actual_value;
        input [15:0] expected_value;
        begin
            test_count = test_count + 1;
            if (actual_value === expected_value) begin
                passed_count = passed_count + 1;
                $display("PASS: %0s (value=%h)", test_name, actual_value);
            end else begin
                failed_count = failed_count + 1;
                $display("FAIL: %0s (expected=%h got=%h)",
                         test_name, expected_value, actual_value);
            end
        end
    endtask

    task transact_port0;
        input [8*48-1:0] test_name;
        input write_request;
        input [15:0] address;
        input [15:0] write_data;
        input [15:0] expected_response;
        begin
            @(negedge clk);
            request_valid0 = 1'b1;
            request_write0 = write_request;
            request_address0 = address;
            request_write_data0 = write_data;
            accepted = 1'b0;
            while (!accepted) begin
                @(posedge clk);
                if (request_ready0)
                    accepted = 1'b1;
            end
            @(negedge clk);
            request_valid0 = 1'b0;
            while (!response_valid0)
                @(negedge clk);
            #1;
            check_word(test_name, response_read_data0, expected_response);
            response_ready0 = 1'b1;
            @(posedge clk);
            #1;
            @(negedge clk);
            response_ready0 = 1'b0;
        end
    endtask

    task transact_port1;
        input [8*48-1:0] test_name;
        input write_request;
        input [15:0] address;
        input [15:0] write_data;
        input [15:0] expected_response;
        begin
            @(negedge clk);
            request_valid1 = 1'b1;
            request_write1 = write_request;
            request_address1 = address;
            request_write_data1 = write_data;
            accepted = 1'b0;
            while (!accepted) begin
                @(posedge clk);
                if (request_ready1)
                    accepted = 1'b1;
            end
            @(negedge clk);
            request_valid1 = 1'b0;
            while (!response_valid1)
                @(negedge clk);
            #1;
            check_word(test_name, response_read_data1, expected_response);
            response_ready1 = 1'b1;
            @(posedge clk);
            #1;
            @(negedge clk);
            response_ready1 = 1'b0;
        end
    endtask

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        request_valid0 = 1'b0;
        request_write0 = 1'b0;
        request_address0 = 16'h0000;
        request_write_data0 = 16'h0000;
        response_ready0 = 1'b0;
        request_valid1 = 1'b0;
        request_write1 = 1'b0;
        request_address1 = 16'h0000;
        request_write_data1 = 16'h0000;
        response_ready1 = 1'b0;
        test_count = 0;
        passed_count = 0;
        failed_count = 0;

        repeat (2) @(posedge clk);
        #1;
        check_condition("Reset clears response state",
                        response_valid0 || response_valid1, 1'b0);
        reset = 1'b0;

        // A port-0 write followed by a port-1 read verifies routing and data.
        transact_port0("Port 0 write response", 1'b1, 16'h0002,
                       16'h1234, 16'h0000);
        transact_port1("Port 1 reads port 0 data", 1'b0, 16'h0002,
                       16'h0000, 16'h1234);

        // Both ports request writes to one address in the same cycle. Reset
        // selected port 0 as first; round-robin then grants port 1 second.
        @(negedge clk);
        request_valid0 = 1'b1;
        request_write0 = 1'b1;
        request_address0 = 16'h0004;
        request_write_data0 = 16'hAAAA;
        request_valid1 = 1'b1;
        request_write1 = 1'b1;
        request_address1 = 16'h0004;
        request_write_data1 = 16'hBBBB;

        first_port = -1;
        while (first_port < 0) begin
            @(posedge clk);
            if (request_ready0)
                first_port = 0;
            else if (request_ready1)
                first_port = 1;
        end
        check_condition("Simultaneous requests granted to one port only",
                        (request_ready0 ^ request_ready1), 1'b1);
        check_condition("Round-robin first grant is port 0",
                        (first_port == 0), 1'b1);

        @(negedge clk);
        if (first_port == 0)
            request_valid0 = 1'b0;
        else
            request_valid1 = 1'b0;

        while (!(response_valid0 || response_valid1))
            @(negedge clk);
        #1;
        second_port = response_valid0 ? 1 : 0;
        check_condition("First write response routed to granted port",
                        (response_valid0 && (first_port == 0)) ||
                        (response_valid1 && (first_port == 1)), 1'b1);
        check_word("First write response data", response_valid0 ?
                   response_read_data0 : response_read_data1, 16'h0000);
        if (response_valid0)
            response_ready0 = 1'b1;
        else
            response_ready1 = 1'b1;
        @(posedge clk);
        #1;
        @(negedge clk);
        response_ready0 = 1'b0;
        response_ready1 = 1'b0;

        // The still-valid second request is accepted after the first response.
        accepted = 1'b0;
        while (!accepted) begin
            @(posedge clk);
            if ((second_port == 1 && request_ready1) ||
                (second_port == 0 && request_ready0))
                accepted = 1'b1;
        end
        check_condition("Second simultaneous request is accepted",
                        accepted, 1'b1);
        @(negedge clk);
        if (second_port == 1)
            request_valid1 = 1'b0;
        else
            request_valid0 = 1'b0;

        while (!(response_valid0 || response_valid1))
            @(negedge clk);
        #1;
        check_condition("Second write response routed to other port",
                        (response_valid0 && (second_port == 0)) ||
                        (response_valid1 && (second_port == 1)), 1'b1);
        check_word("Second write response data", response_valid0 ?
                   response_read_data0 : response_read_data1, 16'h0000);
        if (response_valid0)
            response_ready0 = 1'b1;
        else
            response_ready1 = 1'b1;
        @(posedge clk);
        #1;
        @(negedge clk);
        response_ready0 = 1'b0;
        response_ready1 = 1'b0;

        // Port 1 wins the second same-address write, so its value is retained.
        transact_port0("Arbitrated write winner is visible", 1'b0, 16'h0004,
                       16'h0000, 16'hBBBB);

        // Reset cancels a pending operation but preserves committed memory.
        @(negedge clk);
        request_valid0 = 1'b1;
        request_write0 = 1'b0;
        request_address0 = 16'h0004;
        request_write_data0 = 16'h0000;
        accepted = 1'b0;
        while (!accepted) begin
            @(posedge clk);
            if (request_ready0)
                accepted = 1'b1;
        end
        @(negedge clk);
        request_valid0 = 1'b0;
        reset = 1'b1;
        @(posedge clk);
        #1;
        check_condition("Reset cancels pending response",
                        response_valid0 || response_valid1, 1'b0);
        @(negedge clk);
        reset = 1'b0;
        transact_port1("Committed data survives reset", 1'b0, 16'h0004,
                       16'h0000, 16'hBBBB);

        transact_port0("Out-of-range read returns zero", 1'b0, 16'h0020,
                       16'h0000, 16'h0000);

        $display("\nShared main memory test summary: %0d run, %0d passed, %0d failed.",
                 test_count, passed_count, failed_count);
        if (failed_count == 0)
            $display("OVERALL: PASS");
        else
            $display("OVERALL: FAIL");
        $finish;
    end

endmodule
