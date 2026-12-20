`timescale 1ns/1ps

// PC and instruction interface for a combinational instruction memory.
module instruction_fetch #(
    parameter [15:0] RESET_PC = 16'h0000
) (
    input         clk,
    input         reset,
    input         enable,
    input         branch_enable,
    input         branch_condition_met,
    input  [15:0] branch_offset,
    input         jump_enable,
    input  [11:0] jump_target,
    input  [15:0] instruction_memory_data,
    output reg [15:0] pc,
    output wire [15:0] instruction_address,
    output wire [15:0] instruction
);

    // The PC and instruction-memory address use byte addresses. Instructions
    // are 16 bits, so each sequential instruction advances the PC by 2 bytes.
    assign instruction_address = pc;

    // The instruction memory is read asynchronously at the current PC.
    assign instruction = instruction_memory_data;

    // Reset is synchronous and active-high. enable holds the PC while stalled.
    always @(posedge clk) begin
        if (reset) begin
            pc <= RESET_PC;
        end else if (enable) begin
            // A jump target is encoded as a 12-bit instruction-word address.
            if (jump_enable) begin
                pc <= {3'b000, jump_target, 1'b0};
            end else if (branch_enable && branch_condition_met) begin
                // BEQ displacement is in instruction words relative to PC + 2.
                pc <= pc + 16'd2 + (branch_offset << 1);
            end else begin
                pc <= pc + 16'd2;
            end
        end
    end

endmodule
