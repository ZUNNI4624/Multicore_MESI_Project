`timescale 1ns/1ps

// Two independent processor cores. Each instruction-memory port and each
// private-cache-facing data port remains separate for later MESI integration.
module dual_core_system #(
    parameter [15:0] CORE0_RESET_PC = 16'h0000,
    parameter [15:0] CORE1_RESET_PC = 16'h0000
) (
    input clk,
    input reset,

    output [15:0] core0_instruction_address,
    input  [15:0] core0_instruction_data,
    output        core0_data_request_valid,
    input         core0_data_request_ready,
    output        core0_data_request_write,
    output [15:0] core0_data_address,
    output [15:0] core0_data_write_data,
    input  [15:0] core0_data_read_data,
    input         core0_data_response_valid,
    output        core0_data_response_ready,
    output [15:0] core0_program_counter,
    output        core0_halted,

    output [15:0] core1_instruction_address,
    input  [15:0] core1_instruction_data,
    output        core1_data_request_valid,
    input         core1_data_request_ready,
    output        core1_data_request_write,
    output [15:0] core1_data_address,
    output [15:0] core1_data_write_data,
    input  [15:0] core1_data_read_data,
    input         core1_data_response_valid,
    output        core1_data_response_ready,
    output [15:0] core1_program_counter,
    output        core1_halted
);

    processor_core #(
        .RESET_PC(CORE0_RESET_PC)
    ) core0 (
        .clk(clk),
        .reset(reset),
        .instruction_address(core0_instruction_address),
        .instruction_memory_data(core0_instruction_data),
        .data_request_valid(core0_data_request_valid),
        .data_request_ready(core0_data_request_ready),
        .data_request_write(core0_data_request_write),
        .data_address(core0_data_address),
        .data_write_data(core0_data_write_data),
        .data_read_data(core0_data_read_data),
        .data_response_valid(core0_data_response_valid),
        .data_response_ready(core0_data_response_ready),
        .program_counter(core0_program_counter),
        .halted(core0_halted)
    );

    processor_core #(
        .RESET_PC(CORE1_RESET_PC)
    ) core1 (
        .clk(clk),
        .reset(reset),
        .instruction_address(core1_instruction_address),
        .instruction_memory_data(core1_instruction_data),
        .data_request_valid(core1_data_request_valid),
        .data_request_ready(core1_data_request_ready),
        .data_request_write(core1_data_request_write),
        .data_address(core1_data_address),
        .data_write_data(core1_data_write_data),
        .data_read_data(core1_data_read_data),
        .data_response_valid(core1_data_response_valid),
        .data_response_ready(core1_data_response_ready),
        .program_counter(core1_program_counter),
        .halted(core1_halted)
    );

endmodule
