`timescale 1ns/1ps

// Load/store request unit with a completion-ready memory interface.
module load_store_unit (
    input         clk,
    input         reset,
    input         start,
    input         mem_read,
    input         mem_write,
    input  [15:0] base_address,
    input  [15:0] sign_extended_immediate,
    input  [15:0] store_data,
    input         memory_ready,
    input  [15:0] memory_read_data,
    output wire [15:0] effective_address,
    output wire [15:0] memory_address,
    output wire       memory_read_enable,
    output wire       memory_write_enable,
    output wire [15:0] memory_write_data,
    output reg  [15:0] load_data,
    output wire       busy,
    output reg        done
);

    reg active;
    reg pending_read;
    reg pending_write;
    reg [15:0] pending_address;
    reg [15:0] pending_store_data;

    // The immediate is already sign-extended by instruction_decoder.v.
    // Address arithmetic wraps naturally to the 16-bit byte address space.
    assign effective_address = base_address + sign_extended_immediate;

    // Keep request fields stable while the memory/cache is servicing the access.
    assign memory_address      = pending_address;
    assign memory_write_data   = pending_store_data;
    assign memory_read_enable  = active && pending_read;
    assign memory_write_enable = active && pending_write;
    assign busy                = active;

    // memory_ready indicates that the requested operation has completed.
    // For a load, memory_read_data must be valid when memory_ready is sampled.
    always @(posedge clk) begin
        if (reset) begin
            active             <= 1'b0;
            pending_read       <= 1'b0;
            pending_write      <= 1'b0;
            pending_address    <= 16'h0000;
            pending_store_data <= 16'h0000;
            load_data          <= 16'h0000;
            done               <= 1'b0;
        end else begin
            // done is a one-cycle completion pulse.
            done <= 1'b0;

            if (!active) begin
                // Accept only one well-formed operation at a time.
                if (start && (mem_read ^ mem_write)) begin
                    active             <= 1'b1;
                    pending_read       <= mem_read;
                    pending_write      <= mem_write;
                    pending_address    <= effective_address;
                    pending_store_data <= store_data;
                end
            end else if (memory_ready) begin
                active <= 1'b0;
                done   <= 1'b1;
                if (pending_read)
                    load_data <= memory_read_data;
            end
        end
    end

endmodule
