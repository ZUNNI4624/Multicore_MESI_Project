`timescale 1ns/1ps

module tb_mesi_coherence;

    reg clk;
    reg reset;

    reg cpu_valid0;
    wire cpu_ready0;
    reg cpu_write0;
    reg [15:0] cpu_address0;
    reg [15:0] cpu_wdata0;
    wire cpu_rsp_valid0;
    reg cpu_rsp_ready0;
    wire [15:0] cpu_rdata0;

    reg cpu_valid1;
    wire cpu_ready1;
    reg cpu_write1;
    reg [15:0] cpu_address1;
    reg [15:0] cpu_wdata1;
    wire cpu_rsp_valid1;
    reg cpu_rsp_ready1;
    wire [15:0] cpu_rdata1;

    wire bus_req_valid0;
    wire bus_req_ready0;
    wire [1:0] bus_req_type0;
    wire [15:0] bus_req_address0;
    wire bus_rsp_valid0;
    wire bus_rsp_ready0;
    wire bus_rsp_shared0;
    wire bus_rsp_data_valid0;
    wire [15:0] bus_rsp_data0;

    wire bus_req_valid1;
    wire bus_req_ready1;
    wire [1:0] bus_req_type1;
    wire [15:0] bus_req_address1;
    wire bus_rsp_valid1;
    wire bus_rsp_ready1;
    wire bus_rsp_shared1;
    wire bus_rsp_data_valid1;
    wire [15:0] bus_rsp_data1;

    wire snoop_valid;
    wire [1:0] snoop_type;
    wire [15:0] snoop_address;
    wire snoop_requester_id;
    wire snoop_ready0;
    wire snoop_hit0;
    wire [1:0] snoop_state0;
    wire snoop_dirty0;
    wire [15:0] snoop_data0;
    wire snoop_ready1;
    wire snoop_hit1;
    wire [1:0] snoop_state1;
    wire snoop_dirty1;
    wire [15:0] snoop_data1;

    wire mem_req_valid0;
    wire mem_req_ready0;
    wire mem_req_write0;
    wire [15:0] mem_address0;
    wire [15:0] mem_wdata0;
    wire [15:0] mem_rdata0;
    wire mem_rsp_valid0;
    wire mem_rsp_ready0;
    wire mem_req_valid1;
    wire mem_req_ready1;
    wire mem_req_write1;
    wire [15:0] mem_address1;
    wire [15:0] mem_wdata1;
    wire [15:0] mem_rdata1;
    wire mem_rsp_valid1;
    wire mem_rsp_ready1;

    wire bus_mem_req_valid;
    wire bus_mem_req_ready;
    wire bus_mem_req_write;
    wire [15:0] bus_mem_address;
    wire [15:0] bus_mem_wdata;
    wire bus_mem_rsp_valid;
    wire bus_mem_rsp_ready;
    wire [15:0] bus_mem_rdata;
    reg bus_mem_owns_port0;

    wire shared_req_valid0;
    wire shared_req_ready0;
    wire shared_req_write0;
    wire [15:0] shared_address0;
    wire [15:0] shared_wdata0;
    wire shared_rsp_valid0;
    wire shared_rsp_ready0;
    wire [15:0] shared_rdata0;
    wire shared_req_valid1;
    wire shared_req_write1;
    wire [15:0] shared_address1;
    wire [15:0] shared_wdata1;
    wire shared_req_ready1;
    wire shared_rsp_valid1;
    wire [15:0] shared_rdata1;

    wire [31:0] bus_grants0;
    wire [31:0] bus_grants1;
    integer tests_run;
    integer tests_passed;
    integer tests_failed;
    integer index;
    reg accepted0;
    reg accepted1;

    private_cache #(.CACHE_LINES(2), .CACHE_ID(0)) cache0 (
        .clk(clk), .reset(reset),
        .cpu_request_valid(cpu_valid0), .cpu_request_ready(cpu_ready0),
        .cpu_request_write(cpu_write0), .cpu_address(cpu_address0),
        .cpu_write_data(cpu_wdata0), .cpu_response_valid(cpu_rsp_valid0),
        .cpu_response_ready(cpu_rsp_ready0), .cpu_read_data(cpu_rdata0),
        .bus_request_valid(bus_req_valid0), .bus_request_ready(bus_req_ready0),
        .bus_request_type(bus_req_type0), .bus_request_address(bus_req_address0),
        .bus_response_valid(bus_rsp_valid0), .bus_response_ready(bus_rsp_ready0),
        .bus_response_shared(bus_rsp_shared0),
        .bus_response_data_valid(bus_rsp_data_valid0), .bus_response_data(bus_rsp_data0),
        .bus_snoop_valid(snoop_valid), .bus_snoop_ready(snoop_ready0),
        .bus_snoop_type(snoop_type), .bus_snoop_address(snoop_address),
        .bus_snoop_requester_id(snoop_requester_id), .bus_snoop_hit(snoop_hit0),
        .bus_snoop_state(snoop_state0), .bus_snoop_dirty(snoop_dirty0),
        .bus_snoop_data(snoop_data0),
        .memory_request_valid(mem_req_valid0), .memory_request_ready(mem_req_ready0),
        .memory_request_write(mem_req_write0), .memory_address(mem_address0),
        .memory_write_data(mem_wdata0), .memory_read_data(mem_rdata0),
        .memory_response_valid(mem_rsp_valid0), .memory_response_ready(mem_rsp_ready0)
    );

    private_cache #(.CACHE_LINES(2), .CACHE_ID(1)) cache1 (
        .clk(clk), .reset(reset),
        .cpu_request_valid(cpu_valid1), .cpu_request_ready(cpu_ready1),
        .cpu_request_write(cpu_write1), .cpu_address(cpu_address1),
        .cpu_write_data(cpu_wdata1), .cpu_response_valid(cpu_rsp_valid1),
        .cpu_response_ready(cpu_rsp_ready1), .cpu_read_data(cpu_rdata1),
        .bus_request_valid(bus_req_valid1), .bus_request_ready(bus_req_ready1),
        .bus_request_type(bus_req_type1), .bus_request_address(bus_req_address1),
        .bus_response_valid(bus_rsp_valid1), .bus_response_ready(bus_rsp_ready1),
        .bus_response_shared(bus_rsp_shared1),
        .bus_response_data_valid(bus_rsp_data_valid1), .bus_response_data(bus_rsp_data1),
        .bus_snoop_valid(snoop_valid), .bus_snoop_ready(snoop_ready1),
        .bus_snoop_type(snoop_type), .bus_snoop_address(snoop_address),
        .bus_snoop_requester_id(snoop_requester_id), .bus_snoop_hit(snoop_hit1),
        .bus_snoop_state(snoop_state1), .bus_snoop_dirty(snoop_dirty1),
        .bus_snoop_data(snoop_data1),
        .memory_request_valid(mem_req_valid1), .memory_request_ready(mem_req_ready1),
        .memory_request_write(mem_req_write1), .memory_address(mem_address1),
        .memory_write_data(mem_wdata1), .memory_read_data(mem_rdata1),
        .memory_response_valid(mem_rsp_valid1), .memory_response_ready(mem_rsp_ready1)
    );

    tb_coherence_bus coherence_bus (
        .clk(clk), .reset(reset),
        .request_valid0(bus_req_valid0), .request_ready0(bus_req_ready0),
        .request_type0(bus_req_type0), .request_address0(bus_req_address0),
        .response_valid0(bus_rsp_valid0), .response_ready0(bus_rsp_ready0),
        .response_shared0(bus_rsp_shared0), .response_data_valid0(bus_rsp_data_valid0),
        .response_data0(bus_rsp_data0),
        .request_valid1(bus_req_valid1), .request_ready1(bus_req_ready1),
        .request_type1(bus_req_type1), .request_address1(bus_req_address1),
        .response_valid1(bus_rsp_valid1), .response_ready1(bus_rsp_ready1),
        .response_shared1(bus_rsp_shared1), .response_data_valid1(bus_rsp_data_valid1),
        .response_data1(bus_rsp_data1),
        .snoop_valid(snoop_valid), .snoop_type(snoop_type),
        .snoop_address(snoop_address), .snoop_requester_id(snoop_requester_id),
        .snoop_ready0(snoop_ready0), .snoop_hit0(snoop_hit0),
        .snoop_state0(snoop_state0), .snoop_dirty0(snoop_dirty0),
        .snoop_data0(snoop_data0), .snoop_ready1(snoop_ready1),
        .snoop_hit1(snoop_hit1), .snoop_state1(snoop_state1),
        .snoop_dirty1(snoop_dirty1), .snoop_data1(snoop_data1),
        .memory_request_valid(bus_mem_req_valid),
        .memory_request_ready(bus_mem_req_ready),
        .memory_address(bus_mem_address), .memory_write_data(bus_mem_wdata),
        .memory_response_valid(bus_mem_rsp_valid),
        .memory_response_ready(bus_mem_rsp_ready),
        .grant_count0(bus_grants0), .grant_count1(bus_grants1)
    );

    // A test-only mux lets the coherence bus write back dirty snoop data via
    // memory port 0. A production shared bus/controller will arbitrate this
    // path together with both cache memory ports.
    assign shared_req_valid0 = bus_mem_req_valid || mem_req_valid0;
    assign shared_req_write0 = bus_mem_req_valid ? 1'b1 : mem_req_write0;
    assign shared_address0 = bus_mem_req_valid ? bus_mem_address : mem_address0;
    assign shared_wdata0 = bus_mem_req_valid ? bus_mem_wdata : mem_wdata0;
    assign bus_mem_req_ready = shared_req_ready0 && bus_mem_req_valid;
    assign mem_req_ready0 = shared_req_ready0 && !bus_mem_req_valid;
    assign bus_mem_rsp_valid = shared_rsp_valid0 && bus_mem_owns_port0;
    assign mem_rsp_valid0 = shared_rsp_valid0 && !bus_mem_owns_port0;
    assign shared_rsp_ready0 = bus_mem_owns_port0 ? bus_mem_rsp_ready : mem_rsp_ready0;
    assign bus_mem_rdata = shared_rdata0;
    assign mem_rdata0 = shared_rdata0;

    always @(posedge clk) begin
        if (reset)
            bus_mem_owns_port0 <= 1'b0;
        else begin
            if (bus_mem_req_valid && bus_mem_req_ready)
                bus_mem_owns_port0 <= 1'b1;
            if (shared_rsp_valid0 && shared_rsp_ready0)
                bus_mem_owns_port0 <= 1'b0;
        end
    end

    assign shared_req_valid1 = mem_req_valid1;
    assign shared_req_write1 = mem_req_write1;
    assign shared_address1 = mem_address1;
    assign shared_wdata1 = mem_wdata1;
    assign mem_req_ready1 = shared_req_ready1;
    assign mem_rsp_valid1 = shared_rsp_valid1;
    assign mem_rdata1 = shared_rdata1;

    shared_main_memory #(
        .MEM_WORDS(32), .RESPONSE_LATENCY(3)
    ) memory_model (
        .clk(clk), .reset(reset),
        .request_valid0(shared_req_valid0), .request_ready0(shared_req_ready0),
        .request_write0(shared_req_write0), .request_address0(shared_address0),
        .request_write_data0(shared_wdata0), .response_valid0(shared_rsp_valid0),
        .response_ready0(shared_rsp_ready0), .response_read_data0(shared_rdata0),
        .request_valid1(shared_req_valid1), .request_ready1(shared_req_ready1),
        .request_write1(shared_req_write1), .request_address1(shared_address1),
        .request_write_data1(shared_wdata1), .response_valid1(shared_rsp_valid1),
        .response_ready1(mem_rsp_ready1), .response_read_data1(shared_rdata1)
    );

    always #5 clk = ~clk;

    task check_condition;
        input [8*56-1:0] test_name;
        input actual_value;
        input expected_value;
        begin
            tests_run = tests_run + 1;
            if (actual_value === expected_value) begin
                tests_passed = tests_passed + 1;
                $display("PASS: %0s", test_name);
            end else begin
                tests_failed = tests_failed + 1;
                $display("FAIL: %0s (expected=%b got=%b)",
                         test_name, expected_value, actual_value);
            end
        end
    endtask

    task check_word;
        input [8*56-1:0] test_name;
        input [15:0] actual_value;
        input [15:0] expected_value;
        begin
            tests_run = tests_run + 1;
            if (actual_value === expected_value) begin
                tests_passed = tests_passed + 1;
                $display("PASS: %0s (value=%h)", test_name, actual_value);
            end else begin
                tests_failed = tests_failed + 1;
                $display("FAIL: %0s (expected=%h got=%h)",
                         test_name, expected_value, actual_value);
            end
        end
    endtask

    task core0_access;
        input [8*44-1:0] test_name;
        input write_request;
        input [15:0] address;
        input [15:0] write_value;
        input [15:0] expected_value;
        reg accepted;
        begin
            @(negedge clk);
            cpu_valid0 = 1'b1;
            cpu_write0 = write_request;
            cpu_address0 = address;
            cpu_wdata0 = write_value;
            accepted = 1'b0;
            while (!accepted) begin
                @(posedge clk);
                if (cpu_ready0) accepted = 1'b1;
            end
            @(negedge clk);
            cpu_valid0 = 1'b0;
            while (!cpu_rsp_valid0) @(negedge clk);
            #1;
            check_word(test_name, cpu_rdata0, expected_value);
            cpu_rsp_ready0 = 1'b1;
            @(posedge clk);
            #1;
            @(negedge clk);
            cpu_rsp_ready0 = 1'b0;
        end
    endtask

    task core1_access;
        input [8*44-1:0] test_name;
        input write_request;
        input [15:0] address;
        input [15:0] write_value;
        input [15:0] expected_value;
        reg accepted;
        begin
            @(negedge clk);
            cpu_valid1 = 1'b1;
            cpu_write1 = write_request;
            cpu_address1 = address;
            cpu_wdata1 = write_value;
            accepted = 1'b0;
            while (!accepted) begin
                @(posedge clk);
                if (cpu_ready1) accepted = 1'b1;
            end
            @(negedge clk);
            cpu_valid1 = 1'b0;
            while (!cpu_rsp_valid1) @(negedge clk);
            #1;
            check_word(test_name, cpu_rdata1, expected_value);
            cpu_rsp_ready1 = 1'b1;
            @(posedge clk);
            #1;
            @(negedge clk);
            cpu_rsp_ready1 = 1'b0;
        end
    endtask

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        cpu_valid0 = 1'b0;
        cpu_write0 = 1'b0;
        cpu_address0 = 16'h0000;
        cpu_wdata0 = 16'h0000;
        cpu_rsp_ready0 = 1'b0;
        cpu_valid1 = 1'b0;
        cpu_write1 = 1'b0;
        cpu_address1 = 16'h0000;
        cpu_wdata1 = 16'h0000;
        cpu_rsp_ready1 = 1'b0;
        tests_run = 0;
        tests_passed = 0;
        tests_failed = 0;

        repeat (2) @(posedge clk);
        #1;
        memory_model.memory[0] = 16'h1111;
        memory_model.memory[1] = 16'h2222;
        memory_model.memory[2] = 16'h3333;
        memory_model.memory[3] = 16'h4444;
        memory_model.memory[4] = 16'h5555;
        memory_model.memory[5] = 16'h6666;
        check_condition("Reset leaves Core 0 cache Invalid", cache0.valid_array[0], 1'b0);
        check_condition("Reset leaves Core 1 cache Invalid", cache1.valid_array[0], 1'b0);
        reset = 1'b0;

        core0_access("Core 0 initial read miss", 1'b0, 16'h0000, 16'h0000, 16'h1111);
        check_condition("Core 0 receives Exclusive state", cache0.state_array[0] == 2'b10, 1'b1);
        core1_access("Core 1 reads same block", 1'b0, 16'h0000, 16'h0000, 16'h1111);
        check_condition("Core 0 downgrades to Shared", cache0.state_array[0] == 2'b01, 1'b1);
        check_condition("Core 1 receives Shared state", cache1.state_array[0] == 2'b01, 1'b1);

        core0_access("Core 0 writes shared block", 1'b1, 16'h0000, 16'hCAFE, 16'h0000);
        check_condition("Core 0 upgrades to Modified", cache0.state_array[0] == 2'b11, 1'b1);
        check_condition("Core 1 copy is invalidated", cache1.valid_array[0], 1'b0);

        core1_access("Core 1 reads Core 0 modified data", 1'b0,
                     16'h0000, 16'h0000, 16'hCAFE);
        check_condition("Modified owner downgrades to Shared", cache0.state_array[0] == 2'b01, 1'b1);
        check_condition("Requester shares forwarded data", cache1.state_array[0] == 2'b01, 1'b1);
        check_word("Bus wrote dirty data back to memory", memory_model.memory[0], 16'hCAFE);

        core1_access("Core 1 writes shared block", 1'b1, 16'h0000, 16'hBEEF, 16'h0000);
        check_condition("Core 1 becomes Modified", cache1.state_array[0] == 2'b11, 1'b1);
        check_condition("Core 0 copy is invalidated", cache0.valid_array[0], 1'b0);

        core0_access("Core 0 accesses different block", 1'b0,
                     16'h0002, 16'h0000, 16'h2222);
        check_condition("Different blocks remain independently valid",
                        cache0.state_array[1] == 2'b10 && cache1.state_array[0] == 2'b11,
                        1'b1);

        // Core 1 evicts its dirty address-0 line by reading address 4.
        core1_access("Core 1 dirty eviction read", 1'b0,
                     16'h0004, 16'h0000, 16'h3333);
        check_word("Dirty eviction wrote BEEF to backing memory",
                   memory_model.memory[0], 16'hBEEF);
        check_condition("Evicted line is Valid for replacement block",
                        cache1.valid_array[0], 1'b1);

        core0_access("Core 0 reads final stored value", 1'b0,
                     16'h0000, 16'h0000, 16'hBEEF);
        core1_access("Core 1 reads final stored value", 1'b0,
                     16'h0000, 16'h0000, 16'hBEEF);
        check_word("Backing memory agrees with both caches", memory_model.memory[0], 16'hBEEF);
        check_condition("Both final copies are Shared",
                        cache0.state_array[0] == 2'b01 && cache1.state_array[0] == 2'b01,
                        1'b1);

        // Both caches raise misses together. The bus serializes them and routes
        // each memory response to the cache that owns that transaction.
        @(negedge clk);
        cpu_valid0 = 1'b1; cpu_write0 = 1'b0; cpu_address0 = 16'h0008;
        cpu_wdata0 = 16'h0000;
        cpu_valid1 = 1'b1; cpu_write1 = 1'b0; cpu_address1 = 16'h000A;
        cpu_wdata1 = 16'h0000;
        accepted0 = 1'b0;
        accepted1 = 1'b0;
        while (!accepted0 || !accepted1) begin
            @(posedge clk);
            if (cpu_valid0 && cpu_ready0) accepted0 = 1'b1;
            if (cpu_valid1 && cpu_ready1) accepted1 = 1'b1;
        end
        @(negedge clk);
        cpu_valid0 = 1'b0;
        cpu_valid1 = 1'b0;
        while (!cpu_rsp_valid0 || !cpu_rsp_valid1)
            @(negedge clk);
        #1;
        check_word("Simultaneous Core 0 miss response", cpu_rdata0, 16'h5555);
        check_word("Simultaneous Core 1 miss response", cpu_rdata1, 16'h6666);
        check_condition("Bus accepted transactions from both caches",
                        bus_grants0 > 0 && bus_grants1 > 0, 1'b1);
        cpu_rsp_ready0 = 1'b1;
        cpu_rsp_ready1 = 1'b1;
        @(posedge clk);
        #1;
        @(negedge clk);
        cpu_rsp_ready0 = 1'b0;
        cpu_rsp_ready1 = 1'b0;

        $display("\nMESI coherence test summary: %0d run, %0d passed, %0d failed.",
                 tests_run, tests_passed, tests_failed);
        if (tests_failed == 0)
            $display("OVERALL: PASS");
        else
            $display("OVERALL: FAIL");
        $finish;
    end

endmodule

// Minimal test-only snooping bus; this is not the Phase 3 shared bus.
module tb_coherence_bus (
    input clk,
    input reset,
    input request_valid0,
    output wire request_ready0,
    input [1:0] request_type0,
    input [15:0] request_address0,
    output wire response_valid0,
    input response_ready0,
    output wire response_shared0,
    output wire response_data_valid0,
    output wire [15:0] response_data0,
    input request_valid1,
    output wire request_ready1,
    input [1:0] request_type1,
    input [15:0] request_address1,
    output wire response_valid1,
    input response_ready1,
    output wire response_shared1,
    output wire response_data_valid1,
    output wire [15:0] response_data1,
    output wire snoop_valid,
    output wire [1:0] snoop_type,
    output wire [15:0] snoop_address,
    output wire snoop_requester_id,
    input snoop_ready0,
    input snoop_hit0,
    input [1:0] snoop_state0,
    input snoop_dirty0,
    input [15:0] snoop_data0,
    input snoop_ready1,
    input snoop_hit1,
    input [1:0] snoop_state1,
    input snoop_dirty1,
    input [15:0] snoop_data1,
    output wire memory_request_valid,
    input memory_request_ready,
    output wire [15:0] memory_address,
    output wire [15:0] memory_write_data,
    input memory_response_valid,
    output wire memory_response_ready,
    output reg [31:0] grant_count0,
    output reg [31:0] grant_count1
);

    localparam [2:0] BUS_IDLE = 3'd0;
    localparam [2:0] BUS_SNOOP = 3'd1;
    localparam [2:0] BUS_MEMORY_REQUEST = 3'd2;
    localparam [2:0] BUS_MEMORY_WAIT = 3'd3;
    localparam [2:0] BUS_RESPONSE = 3'd4;

    reg [2:0] state;
    reg prefer_port1;
    reg grant_valid;
    reg grant_port1;
    reg requester_port1;
    reg [1:0] pending_type;
    reg [15:0] pending_address;
    reg response_shared;
    reg response_data_valid;
    reg [15:0] response_data;
    reg [15:0] dirty_data;
    reg [15:0] dirty_address;

    always @(*) begin
        grant_valid = 1'b0;
        grant_port1 = 1'b0;
        if (request_valid0 && request_valid1) begin
            grant_valid = 1'b1;
            grant_port1 = prefer_port1;
        end else if (request_valid0) begin
            grant_valid = 1'b1;
            grant_port1 = 1'b0;
        end else if (request_valid1) begin
            grant_valid = 1'b1;
            grant_port1 = 1'b1;
        end
    end

    assign request_ready0 = (state == BUS_IDLE) && grant_valid && !grant_port1;
    assign request_ready1 = (state == BUS_IDLE) && grant_valid && grant_port1;
    assign response_valid0 = (state == BUS_RESPONSE) && !requester_port1;
    assign response_valid1 = (state == BUS_RESPONSE) && requester_port1;
    assign response_shared0 = response_shared;
    assign response_shared1 = response_shared;
    assign response_data_valid0 = response_data_valid;
    assign response_data_valid1 = response_data_valid;
    assign response_data0 = response_data;
    assign response_data1 = response_data;

    assign snoop_valid = (state == BUS_SNOOP);
    assign snoop_type = pending_type;
    assign snoop_address = pending_address;
    assign snoop_requester_id = requester_port1;

    assign memory_request_valid = (state == BUS_MEMORY_REQUEST);
    assign memory_address = dirty_address;
    assign memory_write_data = dirty_data;
    assign memory_response_ready = (state == BUS_MEMORY_WAIT);

    always @(posedge clk) begin
        if (reset) begin
            state <= BUS_IDLE;
            prefer_port1 <= 1'b0;
            requester_port1 <= 1'b0;
            pending_type <= 2'b00;
            pending_address <= 16'h0000;
            response_shared <= 1'b0;
            response_data_valid <= 1'b0;
            response_data <= 16'h0000;
            dirty_data <= 16'h0000;
            dirty_address <= 16'h0000;
            grant_count0 <= 0;
            grant_count1 <= 0;
        end else begin
            case (state)
                BUS_IDLE: begin
                    if (grant_valid) begin
                        requester_port1 <= grant_port1;
                        pending_type <= grant_port1 ? request_type1 : request_type0;
                        pending_address <= grant_port1 ? request_address1 : request_address0;
                        prefer_port1 <= !grant_port1;
                        if (grant_port1)
                            grant_count1 <= grant_count1 + 1'b1;
                        else
                            grant_count0 <= grant_count0 + 1'b1;
                        state <= BUS_SNOOP;
                    end
                end

                BUS_SNOOP: begin
                    if (snoop_ready0 && snoop_ready1) begin
                        response_shared <= snoop_hit0 || snoop_hit1;
                        if (snoop_dirty0 || snoop_dirty1) begin
                            dirty_data <= snoop_dirty0 ? snoop_data0 : snoop_data1;
                            dirty_address <= pending_address;
                            if (pending_type == 2'b00) begin
                                state <= BUS_MEMORY_REQUEST;
                            end else begin
                                response_data_valid <= 1'b1;
                                response_data <= snoop_dirty0 ? snoop_data0 : snoop_data1;
                                state <= BUS_RESPONSE;
                            end
                        end else begin
                            response_data_valid <= 1'b0;
                            response_data <= 16'h0000;
                            state <= BUS_RESPONSE;
                        end
                    end
                end

                BUS_MEMORY_REQUEST: begin
                    if (memory_request_valid && memory_request_ready)
                        state <= BUS_MEMORY_WAIT;
                end

                BUS_MEMORY_WAIT: begin
                    if (memory_response_valid && memory_response_ready) begin
                        response_shared <= 1'b1;
                        response_data_valid <= 1'b1;
                        response_data <= dirty_data;
                        state <= BUS_RESPONSE;
                    end
                end

                BUS_RESPONSE: begin
                    if ((!requester_port1 && response_ready0) ||
                        (requester_port1 && response_ready1))
                        state <= BUS_IDLE;
                end

                default: state <= BUS_IDLE;
            endcase
        end
    end

endmodule
