`timescale 1ns/1ps

// Combinational 16-bit ALU.
module alu (
    input  [15:0] operand_a,
    input  [15:0] operand_b,
    input  [3:0]  alu_control,
    output reg [15:0] result,
    output wire       zero
);

    always @(*) begin
        case (alu_control)
            4'b0000: result = operand_a + operand_b; // ADD
            4'b0001: result = operand_a - operand_b; // SUB
            4'b0010: result = operand_a & operand_b; // AND
            4'b0011: result = operand_a | operand_b; // OR
            4'b0100: result = operand_a ^ operand_b; // XOR
            4'b0101: result = ~operand_a;            // NOT operand_a
            4'b0110: result = operand_b;              // Pass operand_b
            default: result = 16'h0000;               // Unsupported operation
        endcase
    end

    assign zero = (result == 16'h0000);

endmodule
