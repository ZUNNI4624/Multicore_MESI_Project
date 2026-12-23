`timescale 1ns/1ps

// Direct-mapped, one-word-line MESI cache. CACHE_LINES must be a power of two
// and at least two. CPU, bus, snoop, and backing-memory ports are independent.
module private_cache #(
    parameter integer CACHE_LINES = 4,
    parameter integer CACHE_ID = 0
) (
    input clk,
    input reset,

    // Processor request/response interface (matches processor_core).
    input         cpu_request_valid,
    output wire   cpu_request_ready,
    input         cpu_request_write,
    input  [15:0] cpu_address,
    input  [15:0] cpu_write_data,
    output wire   cpu_response_valid,
    input         cpu_response_ready,
    output wire [15:0] cpu_read_data,

    // Requester side of the Phase 3 coherence bus.
    output wire       bus_request_valid,
    input             bus_request_ready,
    output wire [1:0] bus_request_type,
    output wire [15:0] bus_request_address,
    input             bus_response_valid,
    output reg        bus_response_ready,
    input             bus_response_shared,
    input             bus_response_data_valid,
    input  [15:0]     bus_response_data,

    // Broadcast snoop input and this cache's combinational snoop response.
    input             bus_snoop_valid,
    output wire       bus_snoop_ready,
    input  [1:0]      bus_snoop_type,
    input  [15:0]     bus_snoop_address,
    input             bus_snoop_requester_id,
    output wire       bus_snoop_hit,
    output wire [1:0] bus_snoop_state,
    output wire       bus_snoop_dirty,
    output wire [15:0] bus_snoop_data,

    // Backing-memory request/response interface (matches shared_main_memory).
    output wire       memory_request_valid,
    input             memory_request_ready,
    output wire       memory_request_write,
    output wire [15:0] memory_address,
    output wire [15:0] memory_write_data,
    input  [15:0]     memory_read_data,
    input             memory_response_valid,
    output wire       memory_response_ready,

    // Counts accepted processor accesses only; snoops are not CPU accesses.
    output reg [31:0] cache_hit_count,
    output reg [31:0] cache_miss_count
);

    localparam [1:0] MESI_I = 2'b00;
    localparam [1:0] MESI_S = 2'b01;
    localparam [1:0] MESI_E = 2'b10;
    localparam [1:0] MESI_M = 2'b11;

    localparam [1:0] BUS_RD   = 2'b00;
    localparam [1:0] BUS_RDX  = 2'b01;
    localparam [1:0] BUS_UPGR = 2'b10;

    localparam [3:0] EVENT_NONE             = 4'd0;
    localparam [3:0] EVENT_LOCAL_READ_HIT   = 4'd1;
    localparam [3:0] EVENT_LOCAL_WRITE_HIT  = 4'd2;
    localparam [3:0] EVENT_READ_MISS        = 4'd3;
    localparam [3:0] EVENT_WRITE_MISS       = 4'd4;
    localparam [3:0] EVENT_BUS_RD_COMPLETE  = 4'd5;
    localparam [3:0] EVENT_BUS_RDX_COMPLETE = 4'd6;
    localparam [3:0] EVENT_BUS_UPGR_COMPLETE = 4'd7;
    localparam [3:0] EVENT_SNOOP_BUS_RD     = 4'd8;
    localparam [3:0] EVENT_SNOOP_BUS_RDX    = 4'd9;
    localparam [3:0] EVENT_SNOOP_BUS_UPGR   = 4'd10;

    localparam [2:0] CACHE_IDLE          = 3'd0;
    localparam [2:0] CACHE_BUS_REQUEST   = 3'd1;
    localparam [2:0] CACHE_BUS_WAIT      = 3'd2;
    localparam [2:0] CACHE_MEMORY_REQUEST = 3'd3;
    localparam [2:0] CACHE_MEMORY_WAIT   = 3'd4;
    localparam [2:0] CACHE_BUS_RELEASE   = 3'd5;
    localparam [2:0] CACHE_CPU_RESPONSE  = 3'd6;

    localparam [1:0] MEMORY_FILL = 2'b00;
    localparam [1:0] MEMORY_WRITEBACK = 2'b01;

    function integer clog2;
        input integer value;
        integer remaining;
        begin
            remaining = value - 1;
            clog2 = 0;
            while (remaining > 0) begin
                remaining = remaining >> 1;
                clog2 = clog2 + 1;
            end
            if (clog2 == 0)
                clog2 = 1;
        end
    endfunction

    localparam integer INDEX_BITS = clog2(CACHE_LINES);
    localparam integer TAG_BITS = 15 - INDEX_BITS;

    reg [TAG_BITS-1:0] tag_array [0:CACHE_LINES-1];
    reg [15:0] data_array [0:CACHE_LINES-1];
    reg valid_array [0:CACHE_LINES-1];
    reg [1:0] state_array [0:CACHE_LINES-1];

    reg [2:0] cache_state;
    reg pending_write;
    reg [15:0] pending_address;
    reg [15:0] pending_write_data;
    reg [INDEX_BITS-1:0] pending_index;
    reg [TAG_BITS-1:0] pending_tag;
    reg [1:0] pending_transaction;
    reg [1:0] pending_memory_kind;
    reg [15:0] pending_memory_address;
    reg [15:0] pending_memory_write_data;
    reg [1:0] pending_fill_state;
    reg [15:0] processor_response_data;

    wire [14:0] cpu_word_address = cpu_address[15:1];
    wire [INDEX_BITS-1:0] cpu_index = cpu_word_address[INDEX_BITS-1:0];
    wire [TAG_BITS-1:0] cpu_tag = cpu_word_address[14:INDEX_BITS];
    wire cpu_line_hit = valid_array[cpu_index] && (tag_array[cpu_index] == cpu_tag);

    wire [14:0] snoop_word_address = bus_snoop_address[15:1];
    wire [INDEX_BITS-1:0] snoop_index = snoop_word_address[INDEX_BITS-1:0];
    wire [TAG_BITS-1:0] snoop_tag = snoop_word_address[14:INDEX_BITS];
    wire snoop_line_matches = valid_array[snoop_index] &&
                              (tag_array[snoop_index] == snoop_tag);

    reg [3:0] local_event;
    reg [1:0] local_current_state;
    wire [1:0] local_next_state;
    wire local_bus_request;
    wire [1:0] local_bus_request_type;
    wire local_memory_read_required;
    wire local_writeback_required;
    wire local_invalidate_line;
    wire local_downgrade_line;
    wire local_supply_dirty_data;

    reg [3:0] snoop_event;
    reg [1:0] snoop_current_state;
    wire [1:0] snoop_next_state;
    wire snoop_bus_request_unused;
    wire [1:0] snoop_bus_type_unused;
    wire snoop_memory_read_unused;
    wire snoop_writeback_required;
    wire snoop_invalidate_line;
    wire snoop_downgrade_line;
    wire snoop_supply_dirty_data;

    integer line;

    assign cpu_request_ready = (cache_state == CACHE_IDLE) && !bus_snoop_valid && !reset;
    assign cpu_response_valid = (cache_state == CACHE_CPU_RESPONSE);
    assign cpu_read_data = processor_response_data;

    assign bus_request_valid = (cache_state == CACHE_BUS_REQUEST);
    assign bus_request_type = pending_transaction;
    assign bus_request_address = pending_address;

    assign bus_snoop_ready = !reset;
    assign bus_snoop_hit = bus_snoop_valid &&
                           (bus_snoop_requester_id != CACHE_ID) && snoop_line_matches;
    assign bus_snoop_state = bus_snoop_hit ? state_array[snoop_index] : MESI_I;
    assign bus_snoop_dirty = bus_snoop_hit &&
                             (state_array[snoop_index] == MESI_M);
    assign bus_snoop_data = bus_snoop_dirty ? data_array[snoop_index] : 16'h0000;

    assign memory_request_valid = (cache_state == CACHE_MEMORY_REQUEST);
    assign memory_request_write = (pending_memory_kind == MEMORY_WRITEBACK);
    assign memory_address = pending_memory_address;
    assign memory_write_data = pending_memory_write_data;
    assign memory_response_ready = (cache_state == CACHE_MEMORY_WAIT);

    mesi_controller local_mesi_controller (
        .current_state(local_current_state),
        .event_code(local_event),
        .bus_shared(bus_response_shared),
        .bus_data_valid(bus_response_data_valid),
        .next_state(local_next_state),
        .bus_request(local_bus_request),
        .bus_request_type(local_bus_request_type),
        .memory_read_required(local_memory_read_required),
        .writeback_required(local_writeback_required),
        .invalidate_line(local_invalidate_line),
        .downgrade_line(local_downgrade_line),
        .supply_dirty_data(local_supply_dirty_data)
    );

    mesi_controller snoop_mesi_controller (
        .current_state(snoop_current_state),
        .event_code(snoop_event),
        .bus_shared(1'b0),
        .bus_data_valid(1'b0),
        .next_state(snoop_next_state),
        .bus_request(snoop_bus_request_unused),
        .bus_request_type(snoop_bus_type_unused),
        .memory_read_required(snoop_memory_read_unused),
        .writeback_required(snoop_writeback_required),
        .invalidate_line(snoop_invalidate_line),
        .downgrade_line(snoop_downgrade_line),
        .supply_dirty_data(snoop_supply_dirty_data)
    );

    // Choose the controller event for a local request or bus completion.
    always @(*) begin
        local_event = EVENT_NONE;
        local_current_state = MESI_I;

        if (cache_state == CACHE_IDLE && cpu_request_valid && cpu_request_ready) begin
            if (cpu_line_hit) begin
                local_current_state = state_array[cpu_index];
                if (cpu_request_write)
                    local_event = EVENT_LOCAL_WRITE_HIT;
                else
                    local_event = EVENT_LOCAL_READ_HIT;
            end else if (cpu_request_write) begin
                local_event = EVENT_WRITE_MISS;
            end else begin
                local_event = EVENT_READ_MISS;
            end
        end else if (cache_state == CACHE_BUS_WAIT && bus_response_valid) begin
            if (pending_transaction == BUS_RD)
                local_event = EVENT_BUS_RD_COMPLETE;
            else if (pending_transaction == BUS_RDX)
                local_event = EVENT_BUS_RDX_COMPLETE;
            else
                local_event = EVENT_BUS_UPGR_COMPLETE;
        end
    end

    always @(*) begin
        snoop_event = EVENT_NONE;
        snoop_current_state = MESI_I;
        if (bus_snoop_hit) begin
            snoop_current_state = state_array[snoop_index];
            case (bus_snoop_type)
                BUS_RD: snoop_event = EVENT_SNOOP_BUS_RD;
                BUS_RDX: snoop_event = EVENT_SNOOP_BUS_RDX;
                BUS_UPGR: snoop_event = EVENT_SNOOP_BUS_UPGR;
                default: snoop_event = EVENT_NONE;
            endcase
        end
    end

    // A bus transaction stays locked while a no-owner response is fetched from
    // memory. This prevents another cache from acquiring the block before it is
    // installed in the requester.
    always @(*) begin
        bus_response_ready = 1'b0;
        if (cache_state == CACHE_BUS_WAIT && bus_response_valid) begin
            if ((pending_transaction == BUS_UPGR) || bus_response_data_valid)
                bus_response_ready = 1'b1;
        end else if (cache_state == CACHE_BUS_RELEASE) begin
            bus_response_ready = 1'b1;
        end
    end

    always @(posedge clk) begin
        if (reset) begin
            cache_state <= CACHE_IDLE;
            pending_write <= 1'b0;
            pending_address <= 16'h0000;
            pending_write_data <= 16'h0000;
            pending_index <= {INDEX_BITS{1'b0}};
            pending_tag <= {TAG_BITS{1'b0}};
            pending_transaction <= BUS_RD;
            pending_memory_kind <= MEMORY_FILL;
            pending_memory_address <= 16'h0000;
            pending_memory_write_data <= 16'h0000;
            pending_fill_state <= MESI_I;
            processor_response_data <= 16'h0000;
            cache_hit_count <= 32'd0;
            cache_miss_count <= 32'd0;
            for (line = 0; line < CACHE_LINES; line = line + 1) begin
                tag_array[line] <= {TAG_BITS{1'b0}};
                data_array[line] <= 16'h0000;
                valid_array[line] <= 1'b0;
                state_array[line] <= MESI_I;
            end
        end else begin
            // Count once at the processor request acceptance handshake.
            // Waiting cycles do not repeat this event, and snoops are excluded.
            if (cache_state == CACHE_IDLE && cpu_request_valid && cpu_request_ready) begin
                if (cpu_line_hit)
                    cache_hit_count <= cache_hit_count + 1'b1;
                else
                    cache_miss_count <= cache_miss_count + 1'b1;
            end

            case (cache_state)
                CACHE_IDLE: begin
                    if (cpu_request_valid && cpu_request_ready) begin
                        pending_write <= cpu_request_write;
                        pending_address <= {cpu_address[15:1], 1'b0};
                        pending_write_data <= cpu_write_data;
                        pending_index <= cpu_index;
                        pending_tag <= cpu_tag;

                        if (cpu_line_hit) begin
                            if (!cpu_request_write) begin
                                processor_response_data <= data_array[cpu_index];
                                cache_state <= CACHE_CPU_RESPONSE;
                            end else if (state_array[cpu_index] == MESI_S) begin
                                pending_transaction <= local_bus_request_type;
                                cache_state <= CACHE_BUS_REQUEST;
                            end else begin
                                data_array[cpu_index] <= cpu_write_data;
                                state_array[cpu_index] <= local_next_state;
                                processor_response_data <= 16'h0000;
                                cache_state <= CACHE_CPU_RESPONSE;
                            end
                        end else begin
                            pending_transaction <= local_bus_request_type;
                            if (valid_array[cpu_index] &&
                                (state_array[cpu_index] == MESI_M)) begin
                                pending_memory_kind <= MEMORY_WRITEBACK;
                                pending_memory_address <=
                                    {tag_array[cpu_index], cpu_index, 1'b0};
                                pending_memory_write_data <= data_array[cpu_index];
                                cache_state <= CACHE_MEMORY_REQUEST;
                            end else begin
                                valid_array[cpu_index] <= 1'b0;
                                state_array[cpu_index] <= MESI_I;
                                cache_state <= CACHE_BUS_REQUEST;
                            end
                        end
                    end
                end

                CACHE_BUS_REQUEST: begin
                    if (bus_request_valid && bus_request_ready)
                        cache_state <= CACHE_BUS_WAIT;
                end

                CACHE_BUS_WAIT: begin
                    if (bus_response_valid && bus_response_ready) begin
                        if (pending_transaction == BUS_UPGR) begin
                            state_array[pending_index] <= MESI_M;
                            data_array[pending_index] <= pending_write_data;
                            processor_response_data <= 16'h0000;
                            cache_state <= CACHE_CPU_RESPONSE;
                        end else begin
                            tag_array[pending_index] <= pending_tag;
                            valid_array[pending_index] <= 1'b1;
                            state_array[pending_index] <= local_next_state;
                            if (pending_write) begin
                                data_array[pending_index] <= pending_write_data;
                                processor_response_data <= 16'h0000;
                            end else begin
                                data_array[pending_index] <= bus_response_data;
                                processor_response_data <= bus_response_data;
                            end
                            cache_state <= CACHE_CPU_RESPONSE;
                        end
                    end else if (bus_response_valid &&
                                 (pending_transaction != BUS_UPGR) &&
                                 !bus_response_data_valid) begin
                        pending_fill_state <= local_next_state;
                        pending_memory_kind <= MEMORY_FILL;
                        pending_memory_address <= pending_address;
                        pending_memory_write_data <= 16'h0000;
                        cache_state <= CACHE_MEMORY_REQUEST;
                    end
                end

                CACHE_MEMORY_REQUEST: begin
                    if (memory_request_valid && memory_request_ready)
                        cache_state <= CACHE_MEMORY_WAIT;
                end

                CACHE_MEMORY_WAIT: begin
                    if (memory_response_valid && memory_response_ready) begin
                        if (pending_memory_kind == MEMORY_WRITEBACK) begin
                            valid_array[pending_index] <= 1'b0;
                            state_array[pending_index] <= MESI_I;
                            cache_state <= CACHE_BUS_REQUEST;
                        end else begin
                            tag_array[pending_index] <= pending_tag;
                            valid_array[pending_index] <= 1'b1;
                            state_array[pending_index] <= pending_fill_state;
                            if (pending_write) begin
                                data_array[pending_index] <= pending_write_data;
                                processor_response_data <= 16'h0000;
                            end else begin
                                data_array[pending_index] <= memory_read_data;
                                processor_response_data <= memory_read_data;
                            end
                            cache_state <= CACHE_BUS_RELEASE;
                        end
                    end
                end

                CACHE_BUS_RELEASE: begin
                    if (bus_response_valid && bus_response_ready)
                        cache_state <= CACHE_CPU_RESPONSE;
                end

                CACHE_CPU_RESPONSE: begin
                    if (cpu_response_valid && cpu_response_ready)
                        cache_state <= CACHE_IDLE;
                end

                default: begin
                    cache_state <= CACHE_IDLE;
                end
            endcase

            // A snoop updates this cache's line at the broadcast handshake.
            // A BusRd snooping M supplies dirty data to the bus, which must
            // write it back before returning the BusRd response to its requester.
            if (bus_snoop_valid && bus_snoop_ready && bus_snoop_hit) begin
                state_array[snoop_index] <= snoop_next_state;
                if (snoop_invalidate_line)
                    valid_array[snoop_index] <= 1'b0;
            end
        end
    end

endmodule
