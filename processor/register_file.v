`timescale 1ns/1ps

// Eight 16-bit general-purpose registers with two asynchronous reads.
// R0 is hardwired to zero; writes to R0 are ignored.
module register_file (
    input         clk,
    input         reset,
    input  [2:0]  read_addr_a,
    input  [2:0]  read_addr_b,
    output [15:0] read_data_a,
    output [15:0] read_data_b,
    input         write_enable,
    input  [2:0]  write_addr,
    input  [15:0] write_data
);

    reg [15:0] registers [1:7];
    integer index;

    // Synchronous, active-high reset and rising-edge write.
    always @(posedge clk) begin
        if (reset) begin
            for (index = 1; index < 8; index = index + 1)
                registers[index] <= 16'h0000;
        end else if (write_enable && (write_addr != 3'b000)) begin
            registers[write_addr] <= write_data;
        end
    end

    // Reads are asynchronous. R0 always reads as zero.
    assign read_data_a = (read_addr_a == 3'b000) ? 16'h0000 : registers[read_addr_a];
    assign read_data_b = (read_addr_b == 3'b000) ? 16'h0000 : registers[read_addr_b];

endmodule
