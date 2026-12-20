`timescale 1ns/1ps

// Combinational instruction decoder for the 16-bit processor.
module control_unit (
    input  [3:0] instruction_opcode,
    output reg [3:0] alu_control,
    output reg       reg_write,
    output reg       mem_read,
    output reg       mem_write,
    output reg       branch,
    output reg       jump,
    output reg       alu_src_immediate,
    output reg       mem_to_reg,
    output reg       opcode_valid
);

    // Opcode assignments from the project instruction format.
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

    // ALU control assignments from alu.v.
    localparam [3:0] ALU_ADD  = 4'b0000;
    localparam [3:0] ALU_SUB  = 4'b0001;
    localparam [3:0] ALU_AND  = 4'b0010;
    localparam [3:0] ALU_OR   = 4'b0011;
    localparam [3:0] ALU_XOR  = 4'b0100;
    localparam [3:0] ALU_NOT  = 4'b0101;
    localparam [3:0] ALU_PASS = 4'b0110;

    always @(*) begin
        // Safe defaults also ensure unsupported opcodes cause no side effects.
        alu_control       = ALU_ADD;
        reg_write         = 1'b0;
        mem_read          = 1'b0;
        mem_write         = 1'b0;
        branch            = 1'b0;
        jump              = 1'b0;
        alu_src_immediate = 1'b0;
        mem_to_reg        = 1'b0;
        opcode_valid      = 1'b0;

        case (instruction_opcode)
            OP_ADD: begin
                alu_control  = ALU_ADD;
                reg_write    = 1'b1;
                opcode_valid = 1'b1;
            end
            OP_SUB: begin
                alu_control  = ALU_SUB;
                reg_write    = 1'b1;
                opcode_valid = 1'b1;
            end
            OP_AND: begin
                alu_control  = ALU_AND;
                reg_write    = 1'b1;
                opcode_valid = 1'b1;
            end
            OP_OR: begin
                alu_control  = ALU_OR;
                reg_write    = 1'b1;
                opcode_valid = 1'b1;
            end
            OP_XOR: begin
                alu_control  = ALU_XOR;
                reg_write    = 1'b1;
                opcode_valid = 1'b1;
            end
            OP_NOT: begin
                alu_control  = ALU_NOT;
                reg_write    = 1'b1;
                opcode_valid = 1'b1;
            end
            OP_ADDI: begin
                alu_control       = ALU_ADD;
                reg_write         = 1'b1;
                alu_src_immediate = 1'b1;
                opcode_valid      = 1'b1;
            end
            OP_LD: begin
                alu_control       = ALU_ADD;
                reg_write         = 1'b1;
                mem_read          = 1'b1;
                alu_src_immediate = 1'b1;
                mem_to_reg        = 1'b1;
                opcode_valid      = 1'b1;
            end
            OP_ST: begin
                alu_control       = ALU_ADD;
                mem_write         = 1'b1;
                alu_src_immediate = 1'b1;
                opcode_valid      = 1'b1;
            end
            OP_BEQ: begin
                alu_control  = ALU_SUB;
                branch       = 1'b1;
                opcode_valid = 1'b1;
            end
            OP_JMP: begin
                alu_control  = ALU_PASS;
                jump         = 1'b1;
                opcode_valid = 1'b1;
            end
            default: begin
                // Keep the safe defaults for an unsupported opcode.
            end
        endcase
    end

endmodule
