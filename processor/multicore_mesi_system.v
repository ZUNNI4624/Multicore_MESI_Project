`timescale 1ns/1ps

// Complete two-core system: independent instruction memories and private
// caches, one shared coherence bus, and one serialized memory controller.
module multicore_mesi_system #(
    parameter [15:0] CORE0_RESET_PC = 16'h0000,
    parameter [15:0] CORE1_RESET_PC = 16'h0000,
    parameter integer CACHE_LINES = 4,
    parameter integer MEM_WORDS = 256,
    parameter integer MEMORY_RESPONSE_LATENCY = 2
) (
    input clk,
    input reset,

    output wire [15:0] core0_program_counter,
    output wire        core0_halted,
    output wire [15:0] core1_program_counter,
    output wire        core1_halted,
    output wire        system_done,

    output wire [31:0] bus_grant_count0,
    output wire [31:0] bus_grant_count1,

    output wire [31:0] core0_cache_hit_count,
    output wire [31:0] core0_cache_miss_count,
    output wire [31:0] core1_cache_hit_count,
    output wire [31:0] core1_cache_miss_count,
    output wire [31:0] memory_read_count,
    output wire [31:0] memory_write_count,
    output wire [31:0] memory_transaction_count,
    output wire [31:0] core0_execution_cycle_count,
    output wire [31:0] core1_execution_cycle_count,
    output reg  [31:0] system_execution_cycle_count
);

    wire [15:0] instruction_address0;
    wire [15:0] instruction_data0;
    wire [15:0] instruction_address1;
    wire [15:0] instruction_data1;

    wire cpu_request_valid0;
    wire cpu_request_ready0;
    wire cpu_request_write0;
    wire [15:0] cpu_address0;
    wire [15:0] cpu_write_data0;
    wire cpu_response_valid0;
    wire cpu_response_ready0;
    wire [15:0] cpu_read_data0;

    wire cpu_request_valid1;
    wire cpu_request_ready1;
    wire cpu_request_write1;
    wire [15:0] cpu_address1;
    wire [15:0] cpu_write_data1;
    wire cpu_response_valid1;
    wire cpu_response_ready1;
    wire [15:0] cpu_read_data1;

    wire bus_request_valid0;
    wire bus_request_ready0;
    wire [1:0] bus_request_type0;
    wire [15:0] bus_request_address0;
    wire bus_response_valid0;
    wire bus_response_ready0;
    wire bus_response_shared0;
    wire bus_response_data_valid0;
    wire [15:0] bus_response_data0;

    wire bus_request_valid1;
    wire bus_request_ready1;
    wire [1:0] bus_request_type1;
    wire [15:0] bus_request_address1;
    wire bus_response_valid1;
    wire bus_response_ready1;
    wire bus_response_shared1;
    wire bus_response_data_valid1;
    wire [15:0] bus_response_data1;

    wire bus_snoop_valid;
    wire [1:0] bus_snoop_type;
    wire [15:0] bus_snoop_address;
    wire bus_snoop_requester_id;
    wire bus_snoop_ready0;
    wire bus_snoop_hit0;
    wire [1:0] bus_snoop_state0;
    wire bus_snoop_dirty0;
    wire [15:0] bus_snoop_data0;
    wire bus_snoop_ready1;
    wire bus_snoop_hit1;
    wire [1:0] bus_snoop_state1;
    wire bus_snoop_dirty1;
    wire [15:0] bus_snoop_data1;

    wire cache_memory_request_valid0;
    wire cache_memory_request_ready0;
    wire cache_memory_request_write0;
    wire [15:0] cache_memory_address0;
    wire [15:0] cache_memory_write_data0;
    wire [15:0] cache_memory_read_data0;
    wire cache_memory_response_valid0;
    wire cache_memory_response_ready0;

    wire cache_memory_request_valid1;
    wire cache_memory_request_ready1;
    wire cache_memory_request_write1;
    wire [15:0] cache_memory_address1;
    wire [15:0] cache_memory_write_data1;
    wire [15:0] cache_memory_read_data1;
    wire cache_memory_response_valid1;
    wire cache_memory_response_ready1;

    wire writeback_valid;
    wire writeback_ready;
    wire [15:0] writeback_address;
    wire [15:0] writeback_data;
    wire writeback_response_valid;
    wire writeback_response_ready;

    assign system_done = core0_halted && core1_halted;

    always @(posedge clk) begin
        if (reset)
            system_execution_cycle_count <= 32'd0;
        else if (!system_done)
            system_execution_cycle_count <= system_execution_cycle_count + 1'b1;
    end

    // Separate combinational instruction memories. Their module instances
    // expose independent memory arrays for testbench initialization.
    instruction_memory #(
        .MEM_WORDS(256)
    ) instruction_memory0 (
        .instruction_address(instruction_address0),
        .instruction_memory_data(instruction_data0)
    );

    instruction_memory #(
        .MEM_WORDS(256)
    ) instruction_memory1 (
        .instruction_address(instruction_address1),
        .instruction_memory_data(instruction_data1)
    );

    processor_core #(
        .RESET_PC(CORE0_RESET_PC)
    ) core0 (
        .clk(clk), .reset(reset),
        .instruction_address(instruction_address0),
        .instruction_memory_data(instruction_data0),
        .data_request_valid(cpu_request_valid0),
        .data_request_ready(cpu_request_ready0),
        .data_request_write(cpu_request_write0),
        .data_address(cpu_address0),
        .data_write_data(cpu_write_data0),
        .data_read_data(cpu_read_data0),
        .data_response_valid(cpu_response_valid0),
        .data_response_ready(cpu_response_ready0),
        .program_counter(core0_program_counter),
        .halted(core0_halted),
        .execution_cycle_count(core0_execution_cycle_count)
    );

    processor_core #(
        .RESET_PC(CORE1_RESET_PC)
    ) core1 (
        .clk(clk), .reset(reset),
        .instruction_address(instruction_address1),
        .instruction_memory_data(instruction_data1),
        .data_request_valid(cpu_request_valid1),
        .data_request_ready(cpu_request_ready1),
        .data_request_write(cpu_request_write1),
        .data_address(cpu_address1),
        .data_write_data(cpu_write_data1),
        .data_read_data(cpu_read_data1),
        .data_response_valid(cpu_response_valid1),
        .data_response_ready(cpu_response_ready1),
        .program_counter(core1_program_counter),
        .halted(core1_halted),
        .execution_cycle_count(core1_execution_cycle_count)
    );

    private_cache #(
        .CACHE_LINES(CACHE_LINES), .CACHE_ID(0)
    ) private_cache0 (
        .clk(clk), .reset(reset),
        .cpu_request_valid(cpu_request_valid0),
        .cpu_request_ready(cpu_request_ready0),
        .cpu_request_write(cpu_request_write0),
        .cpu_address(cpu_address0), .cpu_write_data(cpu_write_data0),
        .cpu_response_valid(cpu_response_valid0),
        .cpu_response_ready(cpu_response_ready0), .cpu_read_data(cpu_read_data0),
        .bus_request_valid(bus_request_valid0), .bus_request_ready(bus_request_ready0),
        .bus_request_type(bus_request_type0), .bus_request_address(bus_request_address0),
        .bus_response_valid(bus_response_valid0), .bus_response_ready(bus_response_ready0),
        .bus_response_shared(bus_response_shared0),
        .bus_response_data_valid(bus_response_data_valid0),
        .bus_response_data(bus_response_data0),
        .bus_snoop_valid(bus_snoop_valid), .bus_snoop_ready(bus_snoop_ready0),
        .bus_snoop_type(bus_snoop_type), .bus_snoop_address(bus_snoop_address),
        .bus_snoop_requester_id(bus_snoop_requester_id),
        .bus_snoop_hit(bus_snoop_hit0), .bus_snoop_state(bus_snoop_state0),
        .bus_snoop_dirty(bus_snoop_dirty0), .bus_snoop_data(bus_snoop_data0),
        .memory_request_valid(cache_memory_request_valid0),
        .memory_request_ready(cache_memory_request_ready0),
        .memory_request_write(cache_memory_request_write0),
        .memory_address(cache_memory_address0),
        .memory_write_data(cache_memory_write_data0),
        .memory_read_data(cache_memory_read_data0),
        .memory_response_valid(cache_memory_response_valid0),
        .memory_response_ready(cache_memory_response_ready0),
        .cache_hit_count(core0_cache_hit_count),
        .cache_miss_count(core0_cache_miss_count)
    );

    private_cache #(
        .CACHE_LINES(CACHE_LINES), .CACHE_ID(1)
    ) private_cache1 (
        .clk(clk), .reset(reset),
        .cpu_request_valid(cpu_request_valid1),
        .cpu_request_ready(cpu_request_ready1),
        .cpu_request_write(cpu_request_write1),
        .cpu_address(cpu_address1), .cpu_write_data(cpu_write_data1),
        .cpu_response_valid(cpu_response_valid1),
        .cpu_response_ready(cpu_response_ready1), .cpu_read_data(cpu_read_data1),
        .bus_request_valid(bus_request_valid1), .bus_request_ready(bus_request_ready1),
        .bus_request_type(bus_request_type1), .bus_request_address(bus_request_address1),
        .bus_response_valid(bus_response_valid1), .bus_response_ready(bus_response_ready1),
        .bus_response_shared(bus_response_shared1),
        .bus_response_data_valid(bus_response_data_valid1),
        .bus_response_data(bus_response_data1),
        .bus_snoop_valid(bus_snoop_valid), .bus_snoop_ready(bus_snoop_ready1),
        .bus_snoop_type(bus_snoop_type), .bus_snoop_address(bus_snoop_address),
        .bus_snoop_requester_id(bus_snoop_requester_id),
        .bus_snoop_hit(bus_snoop_hit1), .bus_snoop_state(bus_snoop_state1),
        .bus_snoop_dirty(bus_snoop_dirty1), .bus_snoop_data(bus_snoop_data1),
        .memory_request_valid(cache_memory_request_valid1),
        .memory_request_ready(cache_memory_request_ready1),
        .memory_request_write(cache_memory_request_write1),
        .memory_address(cache_memory_address1),
        .memory_write_data(cache_memory_write_data1),
        .memory_read_data(cache_memory_read_data1),
        .memory_response_valid(cache_memory_response_valid1),
        .memory_response_ready(cache_memory_response_ready1),
        .cache_hit_count(core1_cache_hit_count),
        .cache_miss_count(core1_cache_miss_count)
    );

    shared_bus coherence_bus (
        .clk(clk), .reset(reset),
        .request_valid0(bus_request_valid0), .request_ready0(bus_request_ready0),
        .request_type0(bus_request_type0), .request_address0(bus_request_address0),
        .response_valid0(bus_response_valid0), .response_ready0(bus_response_ready0),
        .response_shared0(bus_response_shared0),
        .response_data_valid0(bus_response_data_valid0), .response_data0(bus_response_data0),
        .request_valid1(bus_request_valid1), .request_ready1(bus_request_ready1),
        .request_type1(bus_request_type1), .request_address1(bus_request_address1),
        .response_valid1(bus_response_valid1), .response_ready1(bus_response_ready1),
        .response_shared1(bus_response_shared1),
        .response_data_valid1(bus_response_data_valid1), .response_data1(bus_response_data1),
        .snoop_valid(bus_snoop_valid), .snoop_ready0(bus_snoop_ready0),
        .snoop_hit0(bus_snoop_hit0), .snoop_state0(bus_snoop_state0),
        .snoop_dirty0(bus_snoop_dirty0), .snoop_data0(bus_snoop_data0),
        .snoop_ready1(bus_snoop_ready1), .snoop_hit1(bus_snoop_hit1),
        .snoop_state1(bus_snoop_state1), .snoop_dirty1(bus_snoop_dirty1),
        .snoop_data1(bus_snoop_data1), .snoop_type(bus_snoop_type),
        .snoop_address(bus_snoop_address), .snoop_requester_id(bus_snoop_requester_id),
        .writeback_valid(writeback_valid), .writeback_ready(writeback_ready),
        .writeback_address(writeback_address), .writeback_data(writeback_data),
        .writeback_response_valid(writeback_response_valid),
        .writeback_response_ready(writeback_response_ready),
        .grant_count0(bus_grant_count0), .grant_count1(bus_grant_count1)
    );

    memory_controller #(
        .MEM_WORDS(MEM_WORDS),
        .RESPONSE_LATENCY(MEMORY_RESPONSE_LATENCY)
    ) system_memory_controller (
        .clk(clk), .reset(reset),
        .cache0_request_valid(cache_memory_request_valid0),
        .cache0_request_ready(cache_memory_request_ready0),
        .cache0_request_write(cache_memory_request_write0),
        .cache0_address(cache_memory_address0),
        .cache0_write_data(cache_memory_write_data0),
        .cache0_response_valid(cache_memory_response_valid0),
        .cache0_response_ready(cache_memory_response_ready0),
        .cache0_read_data(cache_memory_read_data0),
        .cache1_request_valid(cache_memory_request_valid1),
        .cache1_request_ready(cache_memory_request_ready1),
        .cache1_request_write(cache_memory_request_write1),
        .cache1_address(cache_memory_address1),
        .cache1_write_data(cache_memory_write_data1),
        .cache1_response_valid(cache_memory_response_valid1),
        .cache1_response_ready(cache_memory_response_ready1),
        .cache1_read_data(cache_memory_read_data1),
        .writeback_valid(writeback_valid), .writeback_ready(writeback_ready),
        .writeback_address(writeback_address), .writeback_data(writeback_data),
        .writeback_response_valid(writeback_response_valid),
        .writeback_response_ready(writeback_response_ready),
        .memory_read_count(memory_read_count),
        .memory_write_count(memory_write_count),
        .memory_transaction_count(memory_transaction_count)
    );

endmodule
