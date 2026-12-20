`timescale 1ns/1ps

// Combinational instruction memory addressed with byte addresses.
module instruction_memory #(
    parameter integer MEM_WORDS = 256
) (
    input  [15:0] instruction_address,
    output wire [15:0] instruction_memory_data
);

    reg [15:0] memory [0:MEM_WORDS-1];
    wire [14:0] word_index;
    integer index;

    // Each 16-bit instruction occupies two byte addresses. Bit 0 is ignored.
    assign word_index = instruction_address[15:1];

    // Initialize a small program using the project's established encodings:
    // ADD R1,R2,R3; ADDI R4,R1,-1; LD R5,2(R1); ST R5,2(R1);
    // BEQ R1,R2,-2; JMP to instruction word 0.
    initial begin
        for (index = 0; index < MEM_WORDS; index = index + 1)
            memory[index] = 16'h0000;

        if (MEM_WORDS > 0) memory[0] = 16'h0298;
        if (MEM_WORDS > 1) memory[1] = 16'h687F;
        if (MEM_WORDS > 2) memory[2] = 16'h7A42;
        if (MEM_WORDS > 3) memory[3] = 16'h8A42;
        if (MEM_WORDS > 4) memory[4] = 16'h92BE;
        if (MEM_WORDS > 5) memory[5] = 16'hA000;
    end

    // Reads are asynchronous. Addresses outside the configured memory return 0.
    assign instruction_memory_data = (word_index < MEM_WORDS) ?
                                     memory[word_index] : 16'h0000;

endmodule
