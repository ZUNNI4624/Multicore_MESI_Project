`timescale 1ns/1ps

// Combinational MESI transition/action decoder for one cache line.
module mesi_controller (
    input  [1:0] current_state,
    input  [3:0] event_code,
    input        bus_shared,
    input        bus_data_valid,
    output reg [1:0] next_state,
    output reg       bus_request,
    output reg [1:0] bus_request_type,
    output reg       memory_read_required,
    output reg       writeback_required,
    output reg       invalidate_line,
    output reg       downgrade_line,
    output reg       supply_dirty_data
);

    localparam [1:0] MESI_I = 2'b00;
    localparam [1:0] MESI_S = 2'b01;
    localparam [1:0] MESI_E = 2'b10;
    localparam [1:0] MESI_M = 2'b11;

    localparam [1:0] BUS_RD   = 2'b00;
    localparam [1:0] BUS_RDX  = 2'b01;
    localparam [1:0] BUS_UPGR = 2'b10;

    localparam [3:0] EVENT_NONE            = 4'd0;
    localparam [3:0] EVENT_LOCAL_READ_HIT  = 4'd1;
    localparam [3:0] EVENT_LOCAL_WRITE_HIT = 4'd2;
    localparam [3:0] EVENT_READ_MISS       = 4'd3;
    localparam [3:0] EVENT_WRITE_MISS      = 4'd4;
    localparam [3:0] EVENT_BUS_RD_COMPLETE = 4'd5;
    localparam [3:0] EVENT_BUS_RDX_COMPLETE = 4'd6;
    localparam [3:0] EVENT_BUS_UPGR_COMPLETE = 4'd7;
    localparam [3:0] EVENT_SNOOP_BUS_RD    = 4'd8;
    localparam [3:0] EVENT_SNOOP_BUS_RDX   = 4'd9;
    localparam [3:0] EVENT_SNOOP_BUS_UPGR  = 4'd10;
    localparam [3:0] EVENT_EVICT           = 4'd11;

    always @(*) begin
        next_state = current_state;
        bus_request = 1'b0;
        bus_request_type = BUS_RD;
        memory_read_required = 1'b0;
        writeback_required = 1'b0;
        invalidate_line = 1'b0;
        downgrade_line = 1'b0;
        supply_dirty_data = 1'b0;

        case (event_code)
            EVENT_LOCAL_READ_HIT: begin
                // M, E, and S all satisfy local reads without a bus transaction.
            end

            EVENT_LOCAL_WRITE_HIT: begin
                if (current_state == MESI_E)
                    next_state = MESI_M;
                else if (current_state == MESI_S) begin
                    bus_request = 1'b1;
                    bus_request_type = BUS_UPGR;
                end
            end

            EVENT_READ_MISS: begin
                bus_request = 1'b1;
                bus_request_type = BUS_RD;
            end

            EVENT_WRITE_MISS: begin
                bus_request = 1'b1;
                bus_request_type = BUS_RDX;
            end

            EVENT_BUS_RD_COMPLETE: begin
                next_state = bus_shared ? MESI_S : MESI_E;
                memory_read_required = !bus_data_valid;
            end

            EVENT_BUS_RDX_COMPLETE: begin
                next_state = MESI_M;
                memory_read_required = !bus_data_valid;
            end

            EVENT_BUS_UPGR_COMPLETE: begin
                next_state = MESI_M;
            end

            EVENT_SNOOP_BUS_RD: begin
                if (current_state == MESI_E || current_state == MESI_M) begin
                    next_state = MESI_S;
                    downgrade_line = 1'b1;
                end
                if (current_state == MESI_M) begin
                    // The bus must write this data to memory before completing
                    // the BusRd transaction, preserving clean Shared state.
                    writeback_required = 1'b1;
                    supply_dirty_data = 1'b1;
                end
            end

            EVENT_SNOOP_BUS_RDX: begin
                if (current_state != MESI_I) begin
                    next_state = MESI_I;
                    invalidate_line = 1'b1;
                end
                if (current_state == MESI_M)
                    supply_dirty_data = 1'b1;
            end

            EVENT_SNOOP_BUS_UPGR: begin
                if (current_state != MESI_I) begin
                    next_state = MESI_I;
                    invalidate_line = 1'b1;
                end
                // M+S is not a legal stable MESI combination, but expose dirty
                // data if an external bus reports such a transient condition.
                if (current_state == MESI_M) begin
                    supply_dirty_data = 1'b1;
                    writeback_required = 1'b1;
                end
            end

            EVENT_EVICT: begin
                next_state = MESI_I;
                invalidate_line = 1'b1;
                if (current_state == MESI_M)
                    writeback_required = 1'b1;
            end

            default: begin
                // Retain the current state and assert no action.
            end
        endcase
    end

endmodule
