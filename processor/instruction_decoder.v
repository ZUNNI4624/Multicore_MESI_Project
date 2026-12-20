`timescale 1ns/1ps

// Combinational decoder for the processor's 16-bit instruction formats.
module instruction_decoder (
    input  [15:0] instruction,
    output reg [3:0]  opcode,
    output reg [2:0]  rd,
    output reg [2:0]  rs1,
    output reg [2:0]  rs2,
    output reg [5:0]  immediate,
    output reg [15:0] sign_extended_immediate,
    output reg [11:0] jump_target,
    output reg [1:0]  instruction_format,
    output reg        instruction_valid
);

    // Opcodes match control_unit.v.
    localparam [3:0] OP_ADD  = 4'b0000;
    localparam [3:0] OP_SUB  = 4'b0001;
    localparam [3:0] OP_AND  = 4'b0010;
    localparam [3:0] OP_OR   = 4'b0011;
    localparam [3:0] OP_XOR  = 4'b0100;
    localparam [3:0] OP_NOT  = 4'b0101;
    localparam [3:0] OP_ADDI = 4'b0110;
    localparam [3:0] OP_LD   = 4'b0111;
    localparam [3:0] OP_ST   = 4'b1000;
    localparam [3:0] OP_BEQ  = 4'b1001;
    localparam [3:0] OP_JMP  = 4'b1010;

    // Format identifiers: R=00, I=01, B=10, J=11.
    localparam [1:0] FORMAT_R = 2'b00;
    localparam [1:0] FORMAT_I = 2'b01;
    localparam [1:0] FORMAT_B = 2'b10;
    localparam [1:0] FORMAT_J = 2'b11;

    always @(*) begin
        // Defaults keep unused fields clear and unsupported opcodes invalid.
        opcode                   = instruction[15:12];
        rd                       = 3'b000;
        rs1                      = 3'b000;
        rs2                      = 3'b000;
        immediate                = 6'b000000;
        sign_extended_immediate  = 16'h0000;
        jump_target              = 12'h000;
        instruction_format       = FORMAT_R;
        instruction_valid        = 1'b0;

        case (instruction[15:12])
            OP_ADD, OP_SUB, OP_AND, OP_OR, OP_XOR, OP_NOT: begin
                instruction_format = FORMAT_R;
                rd                 = instruction[11:9];
                rs1                = instruction[8:6];
                rs2                = instruction[5:3];
                instruction_valid = 1'b1;
            end

            OP_ADDI, OP_LD: begin
                instruction_format      = FORMAT_I;
                rd                      = instruction[11:9];
                rs1                     = instruction[8:6];
                immediate               = instruction[5:0];
                sign_extended_immediate = {{10{instruction[5]}}, instruction[5:0]};
                instruction_valid       = 1'b1;
            end

            OP_ST: begin
                instruction_format      = FORMAT_I;
                rs2                     = instruction[11:9]; // Store source register
                rs1                     = instruction[8:6];  // Base register
                immediate               = instruction[5:0];
                sign_extended_immediate = {{10{instruction[5]}}, instruction[5:0]};
                instruction_valid       = 1'b1;
            end

            OP_BEQ: begin
                instruction_format      = FORMAT_B;
                rs1                     = instruction[11:9];
                rs2                     = instruction[8:6];
                immediate               = instruction[5:0];
                sign_extended_immediate = {{10{instruction[5]}}, instruction[5:0]};
                instruction_valid       = 1'b1;
            end

            OP_JMP: begin
                instruction_format = FORMAT_J;
                jump_target        = instruction[11:0];
                instruction_valid = 1'b1;
            end

            default: begin
                // Keep defaults for unsupported opcodes.
            end
        endcase
    end

endmodule
