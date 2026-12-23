`timescale 1ns/1ps

module tb_shared_bus;

    localparam [1:0] BUS_RD = 2'b00;
    localparam [1:0] BUS_RDX = 2'b01;
    localparam [1:0] BUS_UPGR = 2'b10;
    localparam [1:0] MESI_I = 2'b00;
    localparam [1:0] MESI_S = 2'b01;
    localparam [1:0] MESI_E = 2'b10;
    localparam [1:0] MESI_M = 2'b11;

    reg clk;
    reg reset;

    reg request_valid0;
    wire request_ready0;
    reg [1:0] request_type0;
    reg [15:0] request_address0;
    wire response_valid0;
    reg response_ready0;
    wire response_shared0;
    wire response_data_valid0;
    wire [15:0] response_data0;

    reg request_valid1;
    wire request_ready1;
    reg [1:0] request_type1;
    reg [15:0] request_address1;
    wire response_valid1;
    reg response_ready1;
    wire response_shared1;
    wire response_data_valid1;
    wire [15:0] response_data1;

    wire snoop_valid;
    reg snoop_ready0;
    reg snoop_hit0;
    reg [1:0] snoop_state0;
    reg snoop_dirty0;
    reg [15:0] snoop_data0;
    reg snoop_ready1;
    reg snoop_hit1;
    reg [1:0] snoop_state1;
    reg snoop_dirty1;
    reg [15:0] snoop_data1;
    wire [1:0] snoop_type;
    wire [15:0] snoop_address;
    wire snoop_requester_id;

    wire writeback_valid;
    reg writeback_ready;
    wire [15:0] writeback_address;
    wire [15:0] writeback_data;
    reg writeback_response_valid;
    wire writeback_response_ready;

    wire [31:0] grant_count0;
    wire [31:0] grant_count1;

    reg [1:0] model_state [0:1];
    reg model_valid [0:1];
    reg [15:0] model_address [0:1];
    reg [15:0] model_data [0:1];
    reg [15:0] committed_address;
    reg [15:0] committed_data;
    integer writeback_count;
    integer tests_run;
    integer tests_passed;
    integer tests_failed;
    integer index;
    integer delay_count;
    reg memory_pending;
    reg accepted0;
    reg accepted1;
    reg [15:0] held_data;
    reg held_shared;
    reg held_data_valid;

    shared_bus dut (
        .clk(clk), .reset(reset),
        .request_valid0(request_valid0), .request_ready0(request_ready0),
        .request_type0(request_type0), .request_address0(request_address0),
        .response_valid0(response_valid0), .response_ready0(response_ready0),
        .response_shared0(response_shared0),
        .response_data_valid0(response_data_valid0), .response_data0(response_data0),
        .request_valid1(request_valid1), .request_ready1(request_ready1),
        .request_type1(request_type1), .request_address1(request_address1),
        .response_valid1(response_valid1), .response_ready1(response_ready1),
        .response_shared1(response_shared1),
        .response_data_valid1(response_data_valid1), .response_data1(response_data1),
        .snoop_valid(snoop_valid),
        .snoop_ready0(snoop_ready0), .snoop_hit0(snoop_hit0),
        .snoop_state0(snoop_state0), .snoop_dirty0(snoop_dirty0),
        .snoop_data0(snoop_data0),
        .snoop_ready1(snoop_ready1), .snoop_hit1(snoop_hit1),
        .snoop_state1(snoop_state1), .snoop_dirty1(snoop_dirty1),
        .snoop_data1(snoop_data1),
        .snoop_type(snoop_type), .snoop_address(snoop_address),
        .snoop_requester_id(snoop_requester_id),
        .writeback_valid(writeback_valid), .writeback_ready(writeback_ready),
        .writeback_address(writeback_address), .writeback_data(writeback_data),
        .writeback_response_valid(writeback_response_valid),
        .writeback_response_ready(writeback_response_ready),
        .grant_count0(grant_count0), .grant_count1(grant_count1)
    );

    always #5 clk = ~clk;

    // A small two-entry cache model supplies exactly the existing private_cache
    // snoop outputs and updates the peer line on each accepted snoop.
    always @(*) begin
        snoop_hit0 = 1'b0;
        snoop_state0 = MESI_I;
        snoop_dirty0 = 1'b0;
        snoop_data0 = 16'h0000;
        snoop_hit1 = 1'b0;
        snoop_state1 = MESI_I;
        snoop_dirty1 = 1'b0;
        snoop_data1 = 16'h0000;

        if (snoop_valid && model_valid[0] && snoop_requester_id &&
            model_address[0] == snoop_address) begin
            snoop_hit0 = 1'b1;
            snoop_state0 = model_state[0];
            snoop_dirty0 = (model_state[0] == MESI_M);
            snoop_data0 = snoop_dirty0 ? model_data[0] : 16'h0000;
        end
        if (snoop_valid && model_valid[1] && !snoop_requester_id &&
            model_address[1] == snoop_address) begin
            snoop_hit1 = 1'b1;
            snoop_state1 = model_state[1];
            snoop_dirty1 = (model_state[1] == MESI_M);
            snoop_data1 = snoop_dirty1 ? model_data[1] : 16'h0000;
        end
    end

    // Delayed writeback completion model. The command is captured on valid /
    // ready; completion arrives three clocks later and remains valid until the
    // bus accepts it.
    always @(posedge clk) begin
        if (reset) begin
            memory_pending <= 1'b0;
            delay_count <= 0;
            writeback_response_valid <= 1'b0;
            committed_address <= 16'h0000;
            committed_data <= 16'h0000;
            writeback_count <= 0;
        end else begin
            if (writeback_valid && writeback_ready) begin
                memory_pending <= 1'b1;
                delay_count <= 3;
                committed_address <= writeback_address;
                committed_data <= writeback_data;
                writeback_count <= writeback_count + 1;
            end else if (memory_pending && !writeback_response_valid) begin
                if (delay_count > 0)
                    delay_count <= delay_count - 1;
                else
                    writeback_response_valid <= 1'b1;
            end

            if (writeback_response_valid && writeback_response_ready) begin
                memory_pending <= 1'b0;
                writeback_response_valid <= 1'b0;
            end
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

    task check_state;
        input [8*64-1:0] name;
        input [1:0] actual_value;
        input [1:0] expected_value;
        begin
            tests_run = tests_run + 1;
            if (actual_value === expected_value) begin
                tests_passed = tests_passed + 1;
                $display("PASS: %0s (state=%b)", name, actual_value);
            end else begin
                tests_failed = tests_failed + 1;
                $display("FAIL: %0s (expected=%b got=%b)",
                         name, expected_value, actual_value);
            end
        end
    endtask

    task transact;
        input requester;
        input [1:0] transaction;
        input [15:0] address;
        input expected_shared;
        input expected_data_valid;
        input [15:0] expected_data;
        input hold_response;
        reg selected_valid;
        begin
            @(negedge clk);
            request_valid0 = !requester;
            request_valid1 = requester;
            request_type0 = transaction;
            request_type1 = transaction;
            request_address0 = address;
            request_address1 = address;
            accepted0 = 1'b0;
            accepted1 = 1'b0;
            while (!(accepted0 || accepted1)) begin
                @(posedge clk);
                if (request_ready0)
                    accepted0 = 1'b1;
                if (request_ready1)
                    accepted1 = 1'b1;
            end
            @(negedge clk);
            request_valid0 = 1'b0;
            request_valid1 = 1'b0;

            selected_valid = 1'b0;
            while (!selected_valid) begin
                @(negedge clk);
                selected_valid = requester ? response_valid1 : response_valid0;
            end
            #1;
            check_bit("Response valid only on selected requester",
                      requester ? response_valid0 : response_valid1, 1'b0);
            check_bit("Response shared field", requester ? response_shared1 : response_shared0,
                      expected_shared);
            check_bit("Response data-valid field",
                      requester ? response_data_valid1 : response_data_valid0,
                      expected_data_valid);
            check_word("Response data", requester ? response_data1 : response_data0,
                       expected_data);

            if (hold_response) begin
                held_data = requester ? response_data1 : response_data0;
                held_shared = requester ? response_shared1 : response_shared0;
                held_data_valid = requester ? response_data_valid1 : response_data_valid0;
                repeat (3) begin
                    @(negedge clk);
                    check_bit("Backpressured response remains valid",
                              requester ? response_valid1 : response_valid0, 1'b1);
                    check_word("Backpressured response data stays stable",
                               requester ? response_data1 : response_data0, held_data);
                    check_bit("Backpressured shared stays stable",
                              requester ? response_shared1 : response_shared0, held_shared);
                    check_bit("Backpressured data-valid stays stable",
                              requester ? response_data_valid1 : response_data_valid0,
                              held_data_valid);
                end
            end

            @(negedge clk);
            if (requester)
                response_ready1 = 1'b1;
            else
                response_ready0 = 1'b1;
            @(posedge clk);
            #1;
            @(negedge clk);
            response_ready0 = 1'b0;
            response_ready1 = 1'b0;
        end
    endtask

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        request_valid0 = 1'b0;
        request_valid1 = 1'b0;
        request_type0 = BUS_RD;
        request_type1 = BUS_RD;
        request_address0 = 16'h0000;
        request_address1 = 16'h0000;
        response_ready0 = 1'b0;
        response_ready1 = 1'b0;
        snoop_ready0 = 1'b1;
        snoop_ready1 = 1'b1;
        writeback_ready = 1'b1;
        writeback_response_valid = 1'b0;
        tests_run = 0;
        tests_passed = 0;
        tests_failed = 0;
        accepted0 = 1'b0;
        accepted1 = 1'b0;
        for (index = 0; index < 2; index = index + 1) begin
            model_state[index] = MESI_I;
            model_valid[index] = 1'b0;
            model_address[index] = 16'h0000;
            model_data[index] = 16'h0000;
        end

        repeat (2) @(posedge clk);
        @(negedge clk);
        reset = 1'b0;

        // No peer copy: BusRd returns unshared with no data.
        transact(1'b0, BUS_RD, 16'h0010, 1'b0, 1'b0, 16'h0000, 1'b0);

        // Clean peer copy: requester receives shared indication; peer E->S.
        model_valid[1] = 1'b1;
        model_state[1] = MESI_E;
        model_address[1] = 16'h0020;
        transact(1'b0, BUS_RD, 16'h0020, 1'b1, 1'b0, 16'h0000, 1'b0);
        check_state("Clean peer downgrades E to S", model_state[1], MESI_S);

        // Modified peer: hold the controller command off, then delay its
        // completion. Bus response must wait for both memory handshakes.
        model_valid[1] = 1'b1;
        model_address[1] = 16'h0030;
        model_state[1] = MESI_M;
        model_data[1] = 16'hCAFE;
        writeback_ready = 1'b0;
        @(negedge clk);
        request_valid0 = 1'b1;
        request_type0 = BUS_RD;
        request_address0 = 16'h0031; // bus aligns byte address to word
        while (!request_ready0)
            @(posedge clk);
        @(negedge clk);
        request_valid0 = 1'b0;
        while (!writeback_valid)
            @(negedge clk);
        check_word("Dirty writeback address is aligned", writeback_address, 16'h0030);
        check_word("Dirty writeback data captured", writeback_data, 16'hCAFE);
        check_bit("No coherence response before writeback acceptance",
                  response_valid0 || response_valid1, 1'b0);
        repeat (2) begin
            @(negedge clk);
            check_bit("Writeback command held until accepted", writeback_valid, 1'b1);
            check_word("Writeback command fields remain stable", writeback_data, 16'hCAFE);
            check_bit("Response waits during delayed writeback",
                      response_valid0 || response_valid1, 1'b0);
        end
        writeback_ready = 1'b1;
        while (!response_valid0)
            @(negedge clk);
        check_word("Dirty word committed to memory model", committed_data, 16'hCAFE);
        check_word("Dirty writeback address committed", committed_address, 16'h0030);
        check_bit("BusRd returns dirty data after writeback", response_data_valid0, 1'b1);
        check_word("BusRd forwards modified data", response_data0, 16'hCAFE);
        check_bit("BusRd dirty owner is reported shared", response_shared0, 1'b1);
        check_state("Modified peer downgraded to Shared", model_state[1], MESI_S);
        repeat (2) begin
            @(negedge clk);
            check_bit("Dirty response survives requester backpressure", response_valid0, 1'b1);
            check_word("Dirty response data remains stable", response_data0, 16'hCAFE);
        end
        response_ready0 = 1'b1;
        @(posedge clk);
        #1;
        @(negedge clk);
        response_ready0 = 1'b0;

        // BusRdX snoops a modified peer, forwards its data, and invalidates it.
        model_valid[1] = 1'b1;
        model_address[1] = 16'h0040;
        model_state[1] = MESI_M;
        model_data[1] = 16'hBEEF;
        transact(1'b0, BUS_RDX, 16'h0040, 1'b1, 1'b1, 16'hBEEF, 1'b0);
        check_state("BusRdX invalidates modified peer", model_state[1], MESI_I);

        // BusUpgr invalidates a clean shared peer and has no data payload.
        model_valid[1] = 1'b1;
        model_address[1] = 16'h0050;
        model_state[1] = MESI_S;
        model_data[1] = 16'hBEEF;
        transact(1'b0, BUS_UPGR, 16'h0050, 1'b1, 1'b0, 16'h0000, 1'b0);
        check_state("BusUpgr invalidates shared peer", model_state[1], MESI_I);

        // Simultaneous requests: round-robin should grant cache 1 first after
        // the preceding cache-0 grant, then cache 0 on the next arbitration.
        @(negedge clk);
        request_valid0 = 1'b1;
        request_valid1 = 1'b1;
        request_type0 = BUS_RD;
        request_type1 = BUS_RD;
        request_address0 = 16'h0060;
        request_address1 = 16'h0070;
        accepted0 = 1'b0;
        accepted1 = 1'b0;
        while (!(accepted0 || accepted1)) begin
            @(posedge clk);
            if (request_ready0)
                accepted0 = 1'b1;
            if (request_ready1)
                accepted1 = 1'b1;
        end
        check_bit("Simultaneous requests grant exactly one requester",
                  request_ready0 ^ request_ready1, 1'b1);
        check_bit("Round-robin first grant is cache 1", accepted1, 1'b1);
        @(negedge clk);
        request_valid1 = 1'b0;
        while (!response_valid1)
            @(negedge clk);
        check_bit("First simultaneous response routed to cache 1", response_valid0, 1'b0);
        response_ready1 = 1'b1;
        @(posedge clk);
        #1;
        @(negedge clk);
        response_ready1 = 1'b0;
        while (!request_ready0)
            @(posedge clk);
        accepted0 = 1'b1;
        @(negedge clk);
        request_valid0 = 1'b0;
        while (!response_valid0)
            @(negedge clk);
        check_bit("Round-robin second grant goes to cache 0", response_valid0, 1'b1);
        check_bit("Second response is not routed to cache 1", response_valid1, 1'b0);
        response_ready0 = 1'b1;
        @(posedge clk);
        #1;
        @(negedge clk);
        response_ready0 = 1'b0;

        check_bit("Cache 0 grant counter advanced", grant_count0 >= 32'd5, 1'b1);
        check_bit("Cache 1 grant counter advanced", grant_count1 >= 32'd1, 1'b1);
        check_bit("Dirty writeback was issued once", writeback_count == 1, 1'b1);

        $display("\nShared bus test summary: %0d run, %0d passed, %0d failed.",
                 tests_run, tests_passed, tests_failed);
        if (tests_failed == 0)
            $display("OVERALL: PASS");
        else
            $display("OVERALL: FAIL");
        $finish;
    end

    // Apply the same snoop state transitions used by private_cache's
    // mesi_controller for the supported BusRd/BusRdX/BusUpgr requests.
    always @(posedge clk) begin
        if (!reset && snoop_valid && snoop_ready0 && snoop_ready1) begin
            for (index = 0; index < 2; index = index + 1) begin
                if (model_valid[index] && model_address[index] == snoop_address &&
                    index != snoop_requester_id) begin
                    case (snoop_type)
                        BUS_RD: begin
                            if (model_state[index] == MESI_E ||
                                model_state[index] == MESI_M)
                                model_state[index] <= MESI_S;
                        end
                        BUS_RDX, BUS_UPGR: begin
                            model_state[index] <= MESI_I;
                            model_valid[index] <= 1'b0;
                        end
                        default: begin end
                    endcase
                end
            end
        end
    end

endmodule
