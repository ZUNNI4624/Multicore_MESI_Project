`timescale 1ns/1ps

module tb_private_cache;

    reg clk;
    reg reset;

    reg cpu_request_valid;
    wire cpu_request_ready;
    reg cpu_request_write;
    reg [15:0] cpu_address;
    reg [15:0] cpu_write_data;
    wire cpu_response_valid;
    reg cpu_response_ready;
    wire [15:0] cpu_read_data;

    wire bus_request_valid;
    wire bus_request_ready;
    wire [1:0] bus_request_type;
    wire [15:0] bus_request_address;
    wire bus_response_valid;
    wire bus_response_ready;
    wire bus_response_shared;
    wire bus_response_data_valid;
    wire [15:0] bus_response_data;
    wire [31:0] bus_read_count;
    wire [31:0] bus_write_exclusive_count;
    wire [31:0] bus_upgrade_count;

    reg bus_snoop_valid;
    wire bus_snoop_ready;
    reg [1:0] bus_snoop_type;
    reg [15:0] bus_snoop_address;
    reg bus_snoop_requester_id;
    wire bus_snoop_hit;
    wire [1:0] bus_snoop_state;
    wire bus_snoop_dirty;
    wire [15:0] bus_snoop_data;

    wire memory_request_valid;
    wire memory_request_ready;
    wire memory_request_write;
    wire [15:0] memory_address;
    wire [15:0] memory_write_data;
    wire [15:0] memory_read_data;
    wire memory_response_valid;
    wire memory_response_ready;
    wire [31:0] cache_hit_count;
    wire [31:0] cache_miss_count;
    wire unused_response_valid1;
    wire unused_response_ready1;
    wire [15:0] unused_response_data1;
    wire unused_request_ready1;
    reg memory_wait_seen;
    integer memory_wait_cycles;
    integer backing_request_count;
    reg [31:0] reference_hit_count;
    reg [31:0] reference_miss_count;
    integer tests_run;
    integer tests_passed;
    integer tests_failed;
    integer i;

    reg memory_request_valid1;
    reg memory_request_write1;
    reg [15:0] memory_address1;
    reg [15:0] memory_write_data1;

    private_cache #(
        .CACHE_LINES(2),
        .CACHE_ID(0)
    ) dut (
        .clk(clk), .reset(reset),
        .cpu_request_valid(cpu_request_valid),
        .cpu_request_ready(cpu_request_ready),
        .cpu_request_write(cpu_request_write),
        .cpu_address(cpu_address),
        .cpu_write_data(cpu_write_data),
        .cpu_response_valid(cpu_response_valid),
        .cpu_response_ready(cpu_response_ready),
        .cpu_read_data(cpu_read_data),
        .bus_request_valid(bus_request_valid),
        .bus_request_ready(bus_request_ready),
        .bus_request_type(bus_request_type),
        .bus_request_address(bus_request_address),
        .bus_response_valid(bus_response_valid),
        .bus_response_ready(bus_response_ready),
        .bus_response_shared(bus_response_shared),
        .bus_response_data_valid(bus_response_data_valid),
        .bus_response_data(bus_response_data),
        .bus_snoop_valid(bus_snoop_valid),
        .bus_snoop_ready(bus_snoop_ready),
        .bus_snoop_type(bus_snoop_type),
        .bus_snoop_address(bus_snoop_address),
        .bus_snoop_requester_id(bus_snoop_requester_id),
        .bus_snoop_hit(bus_snoop_hit),
        .bus_snoop_state(bus_snoop_state),
        .bus_snoop_dirty(bus_snoop_dirty),
        .bus_snoop_data(bus_snoop_data),
        .memory_request_valid(memory_request_valid),
        .memory_request_ready(memory_request_ready),
        .memory_request_write(memory_request_write),
        .memory_address(memory_address),
        .memory_write_data(memory_write_data),
        .memory_read_data(memory_read_data),
        .memory_response_valid(memory_response_valid),
        .memory_response_ready(memory_response_ready),
        .cache_hit_count(cache_hit_count),
        .cache_miss_count(cache_miss_count)
    );

    tb_single_bus #(.LATENCY(2)) bus_model (
        .clk(clk), .reset(reset),
        .request_valid(bus_request_valid),
        .request_ready(bus_request_ready),
        .request_type(bus_request_type),
        .request_address(bus_request_address),
        .response_valid(bus_response_valid),
        .response_ready(bus_response_ready),
        .response_shared(bus_response_shared),
        .response_data_valid(bus_response_data_valid),
        .response_data(bus_response_data),
        .read_count(bus_read_count),
        .write_exclusive_count(bus_write_exclusive_count),
        .upgrade_count(bus_upgrade_count)
    );

    shared_main_memory #(
        .MEM_WORDS(16),
        .RESPONSE_LATENCY(3)
    ) memory_model (
        .clk(clk), .reset(reset),
        .request_valid0(memory_request_valid),
        .request_ready0(memory_request_ready),
        .request_write0(memory_request_write),
        .request_address0(memory_address),
        .request_write_data0(memory_write_data),
        .response_valid0(memory_response_valid),
        .response_ready0(memory_response_ready),
        .response_read_data0(memory_read_data),
        .request_valid1(memory_request_valid1),
        .request_ready1(unused_request_ready1),
        .request_write1(memory_request_write1),
        .request_address1(memory_address1),
        .request_write_data1(memory_write_data1),
        .response_valid1(unused_response_valid1),
        .response_ready1(unused_response_ready1),
        .response_read_data1(unused_response_data1)
    );

    always #5 clk = ~clk;

    always @(posedge clk) begin
        if (reset) begin
            memory_wait_seen <= 1'b0;
            memory_wait_cycles <= 0;
            backing_request_count <= 0;
            reference_hit_count <= 32'd0;
            reference_miss_count <= 32'd0;
        end else begin
            if (memory_request_valid && memory_request_ready)
                backing_request_count <= backing_request_count + 1;
            if (memory_response_ready && !memory_response_valid) begin
                memory_wait_seen <= 1'b1;
                memory_wait_cycles <= memory_wait_cycles + 1;
            end
            if (cpu_request_valid && cpu_request_ready) begin
                if (dut.cpu_line_hit)
                    reference_hit_count <= reference_hit_count + 1'b1;
                else
                    reference_miss_count <= reference_miss_count + 1'b1;
            end
        end
    end

    task check_condition;
        input [8*64-1:0] test_name;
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
        input [8*64-1:0] test_name;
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

    task check_state;
        input [8*64-1:0] test_name;
        input [1:0] actual_value;
        input [1:0] expected_value;
        begin
            tests_run = tests_run + 1;
            if (actual_value === expected_value) begin
                tests_passed = tests_passed + 1;
                $display("PASS: %0s (state=%b)", test_name, actual_value);
            end else begin
                tests_failed = tests_failed + 1;
                $display("FAIL: %0s (expected=%b got=%b)",
                         test_name, expected_value, actual_value);
            end
        end
    endtask

    task cpu_transaction;
        input [8*64-1:0] test_name;
        input write_request;
        input [15:0] address;
        input [15:0] write_value;
        input [15:0] expected_value;
        reg accepted;
        begin
            @(negedge clk);
            cpu_request_valid = 1'b1;
            cpu_request_write = write_request;
            cpu_address = address;
            cpu_write_data = write_value;
            accepted = 1'b0;
            while (!accepted) begin
                @(posedge clk);
                if (cpu_request_ready)
                    accepted = 1'b1;
            end
            @(negedge clk);
            cpu_request_valid = 1'b0;
            while (!cpu_response_valid)
                @(negedge clk);
            #1;
            check_word(test_name, cpu_read_data, expected_value);
            cpu_response_ready = 1'b1;
            @(posedge clk);
            #1;
            @(negedge clk);
            cpu_response_ready = 1'b0;
        end
    endtask

    task send_snoop;
        input [1:0] snoop_type_value;
        input [15:0] snoop_address_value;
        input expected_hit;
        input expected_dirty;
        input [15:0] expected_data;
        input [1:0] expected_state;
        begin
            @(negedge clk);
            bus_snoop_valid = 1'b1;
            bus_snoop_type = snoop_type_value;
            bus_snoop_address = snoop_address_value;
            bus_snoop_requester_id = 1'b1;
            #1;
            check_condition("Snoop response hit", bus_snoop_hit, expected_hit);
            check_condition("Snoop dirty indication", bus_snoop_dirty, expected_dirty);
            check_word("Snoop data", bus_snoop_data, expected_data);
            @(posedge clk);
            #1;
            check_state("Snoop state transition",
                        dut.state_array[snoop_address_value[1]], expected_state);
            @(negedge clk);
            bus_snoop_valid = 1'b0;
        end
    endtask

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        cpu_request_valid = 1'b0;
        cpu_request_write = 1'b0;
        cpu_address = 16'h0000;
        cpu_write_data = 16'h0000;
        cpu_response_ready = 1'b0;
        bus_snoop_valid = 1'b0;
        bus_snoop_type = 2'b00;
        bus_snoop_address = 16'h0000;
        bus_snoop_requester_id = 1'b1;
        memory_request_valid1 = 1'b0;
        memory_request_write1 = 1'b0;
        memory_address1 = 16'h0000;
        memory_write_data1 = 16'h0000;
        tests_run = 0;
        tests_passed = 0;
        tests_failed = 0;

        repeat (2) @(posedge clk);
        #1;
        memory_model.memory[0] = 16'h1111;
        memory_model.memory[2] = 16'h2222;
        memory_model.memory[4] = 16'h3333;
        memory_model.memory[6] = 16'h4444;
        reset = 1'b0;

        check_condition("Reset starts cache line invalid", dut.valid_array[0], 1'b0);
        cpu_transaction("Initial read miss returns memory data", 1'b0,
                        16'h0000, 16'h0000, 16'h1111);
        check_state("Read miss installs Exclusive line", dut.state_array[0], 2'b10);
        cpu_transaction("Read hit returns cached data", 1'b0,
                        16'h0000, 16'h0000, 16'h1111);

        cpu_transaction("Write hit in E updates line", 1'b1,
                        16'h0000, 16'h5555, 16'h0000);
        check_state("Write hit transitions E to M", dut.state_array[0], 2'b11);
        cpu_transaction("Read hit in M returns modified data", 1'b0,
                        16'h0000, 16'h0000, 16'h5555);

        send_snoop(2'b00, 16'h0000, 1'b1, 1'b1, 16'h5555, 2'b01);
        check_state("BusRd downgrades Modified to Shared", dut.state_array[0], 2'b01);
        cpu_transaction("Write hit in S requests upgrade", 1'b1,
                        16'h0000, 16'h6666, 16'h0000);
        check_state("BusUpgr moves Shared to Modified", dut.state_array[0], 2'b11);

        // Address 4 maps to the same line as address 0 and evicts dirty data.
        cpu_transaction("Read miss replaces dirty line", 1'b0,
                        16'h0004, 16'h0000, 16'h2222);
        check_word("Dirty victim written back", memory_model.memory[0], 16'h6666);
        check_state("Replacement line is Exclusive", dut.state_array[0], 2'b10);

        send_snoop(2'b00, 16'h0004, 1'b1, 1'b0, 16'h0000, 2'b01);
        check_state("Clean Exclusive line downgrades to Shared", dut.state_array[0], 2'b01);
        cpu_transaction("Write hit in Shared after upgrade", 1'b1,
                        16'h0004, 16'h7777, 16'h0000);
        send_snoop(2'b01, 16'h0004, 1'b1, 1'b1, 16'h7777, 2'b00);
        check_condition("BusRdX invalidates local line",
                        dut.valid_array[0], 1'b0);

        cpu_transaction("Write miss allocates Modified line", 1'b1,
                        16'h0008, 16'h9999, 16'h0000);
        check_state("Write miss reaches Modified state", dut.state_array[0], 2'b11);
        cpu_transaction("Write miss hit returns updated data", 1'b0,
                        16'h0008, 16'h0000, 16'h9999);
        cpu_transaction("Second dirty replacement reads new line", 1'b0,
                        16'h000C, 16'h0000, 16'h4444);
        check_word("Second dirty victim reaches backing memory",
                   memory_model.memory[4], 16'h9999);

        check_condition("Delayed memory response was observed", memory_wait_seen, 1'b1);
        check_condition("Cache issued backing-memory transactions",
                        backing_request_count > 0, 1'b1);
        check_condition("Delayed bus responses were observed",
                        bus_read_count > 0 && bus_write_exclusive_count > 0 &&
                        bus_upgrade_count > 0, 1'b1);
        check_word("Cache hit counter matches accepted hit requests",
                   cache_hit_count[15:0], reference_hit_count[15:0]);
        check_word("Cache miss counter matches accepted miss requests",
                   cache_miss_count[15:0], reference_miss_count[15:0]);
        check_word("Every accepted CPU request counted once",
                   (cache_hit_count + cache_miss_count),
                   (reference_hit_count + reference_miss_count));

        $display("\nPrivate cache test summary: %0d run, %0d passed, %0d failed.",
                 tests_run, tests_passed, tests_failed);
        if (tests_failed == 0)
            $display("OVERALL: PASS");
        else
            $display("OVERALL: FAIL");
        $finish;
    end

endmodule

// Single-request test bus. Coherence interaction is tested in tb_mesi_coherence.
module tb_single_bus #(
    parameter integer LATENCY = 2
) (
    input clk,
    input reset,
    input request_valid,
    output wire request_ready,
    input [1:0] request_type,
    input [15:0] request_address,
    output wire response_valid,
    input response_ready,
    output wire response_shared,
    output wire response_data_valid,
    output wire [15:0] response_data,
    output reg [31:0] read_count,
    output reg [31:0] write_exclusive_count,
    output reg [31:0] upgrade_count
);

    reg active;
    reg response_active;
    reg [31:0] delay_count;
    reg [1:0] pending_type;
    reg [15:0] pending_address;

    assign request_ready = !active && !response_active;
    assign response_valid = response_active;
    assign response_shared = 1'b0;
    assign response_data_valid = 1'b0;
    assign response_data = 16'h0000;

    always @(posedge clk) begin
        if (reset) begin
            active <= 1'b0;
            response_active <= 1'b0;
            delay_count <= 0;
            pending_type <= 2'b00;
            pending_address <= 16'h0000;
            read_count <= 0;
            write_exclusive_count <= 0;
            upgrade_count <= 0;
        end else begin
            if (request_valid && request_ready) begin
                active <= 1'b1;
                delay_count <= LATENCY;
                pending_type <= request_type;
                pending_address <= request_address;
                case (request_type)
                    2'b00: read_count <= read_count + 1'b1;
                    2'b01: write_exclusive_count <= write_exclusive_count + 1'b1;
                    2'b10: upgrade_count <= upgrade_count + 1'b1;
                    default: begin end
                endcase
            end
            if (active) begin
                if (delay_count == 0) begin
                    active <= 1'b0;
                    response_active <= 1'b1;
                end else begin
                    delay_count <= delay_count - 1'b1;
                end
            end
            if (response_active && response_ready)
                response_active <= 1'b0;
        end
    end

endmodule
