`timescale 1ns/1ps

// Serialized two-cache MESI coherence bus.
//
// A BusRd that snoops a Modified line writes the owner's data through the
// writeback command/response port before the requester receives its response.
// The memory controller must accept one writeback command, perform the write,
// and return a completion response. No shared-memory read data is needed here.
module shared_bus (
    input clk,
    input reset,

    // Cache 0 coherence request and response.
    input         request_valid0,
    output wire   request_ready0,
    input  [1:0]  request_type0,
    input  [15:0] request_address0,
    output wire   response_valid0,
    input         response_ready0,
    output wire   response_shared0,
    output wire   response_data_valid0,
    output wire [15:0] response_data0,

    // Cache 1 coherence request and response.
    input         request_valid1,
    output wire   request_ready1,
    input  [1:0]  request_type1,
    input  [15:0] request_address1,
    output wire   response_valid1,
    input         response_ready1,
    output wire   response_shared1,
    output wire   response_data_valid1,
    output wire [15:0] response_data1,

    // Broadcast snoop interface; signal meanings match private_cache.
    output wire       snoop_valid,
    input             snoop_ready0,
    input             snoop_hit0,
    input  [1:0]      snoop_state0,
    input             snoop_dirty0,
    input  [15:0]     snoop_data0,
    input             snoop_ready1,
    input             snoop_hit1,
    input  [1:0]      snoop_state1,
    input             snoop_dirty1,
    input  [15:0]     snoop_data1,
    output wire [1:0] snoop_type,
    output wire [15:0] snoop_address,
    output wire       snoop_requester_id,

    // Writeback command to the Phase 3 memory controller.
    // Command handshake: writeback_valid && writeback_ready.
    // Completion handshake: writeback_response_valid &&
    //                       writeback_response_ready.
    output wire       writeback_valid,
    input             writeback_ready,
    output wire [15:0] writeback_address,
    output wire [15:0] writeback_data,
    input             writeback_response_valid,
    output wire       writeback_response_ready,

    // Useful counters: increment once per accepted coherence request.
    output reg [31:0] grant_count0,
    output reg [31:0] grant_count1
);

    localparam [1:0] BUS_RD   = 2'b00;
    localparam [1:0] BUS_RDX  = 2'b01;
    localparam [1:0] BUS_UPGR = 2'b10;

    localparam [2:0] STATE_IDLE          = 3'd0;
    localparam [2:0] STATE_SNOOP         = 3'd1;
    localparam [2:0] STATE_WRITEBACK_REQ = 3'd2;
    localparam [2:0] STATE_WRITEBACK_RSP = 3'd3;
    localparam [2:0] STATE_RESPONSE      = 3'd4;

    reg [2:0] state;
    reg prefer_requester1;
    reg requester1;
    reg [1:0] pending_type;
    reg [15:0] pending_address;

    reg response_shared;
    reg response_data_valid;
    reg [15:0] response_data;

    reg peer_hit;
    reg [1:0] peer_state;
    reg peer_dirty;
    reg [15:0] peer_data;
    reg [15:0] writeback_address_register;
    reg [15:0] writeback_data_register;

    reg grant_valid;
    reg grant_requester1;
    reg selected_peer_hit;
    reg [1:0] selected_peer_state;
    reg selected_peer_dirty;
    reg [15:0] selected_peer_data;

    always @(*) begin
        grant_valid = 1'b0;
        grant_requester1 = 1'b0;

        if (request_valid0 && request_valid1) begin
            grant_valid = 1'b1;
            grant_requester1 = prefer_requester1;
        end else if (request_valid0) begin
            grant_valid = 1'b1;
            grant_requester1 = 1'b0;
        end else if (request_valid1) begin
            grant_valid = 1'b1;
            grant_requester1 = 1'b1;
        end
    end

    // The snoop interface returns a hit only from the peer, because each
    // private_cache already suppresses a hit when requester_id matches itself.
    always @(*) begin
        selected_peer_hit = 1'b0;
        selected_peer_state = 2'b00;
        selected_peer_dirty = 1'b0;
        selected_peer_data = 16'h0000;

        if (!requester1) begin
            selected_peer_hit = snoop_hit1;
            selected_peer_state = snoop_state1;
            selected_peer_dirty = snoop_dirty1;
            selected_peer_data = snoop_data1;
        end else begin
            selected_peer_hit = snoop_hit0;
            selected_peer_state = snoop_state0;
            selected_peer_dirty = snoop_dirty0;
            selected_peer_data = snoop_data0;
        end
    end

    assign request_ready0 = (state == STATE_IDLE) && grant_valid &&
                            !grant_requester1 && !reset;
    assign request_ready1 = (state == STATE_IDLE) && grant_valid &&
                            grant_requester1 && !reset;

    assign response_valid0 = (state == STATE_RESPONSE) && !requester1;
    assign response_valid1 = (state == STATE_RESPONSE) && requester1;
    assign response_shared0 = response_valid0 ? response_shared : 1'b0;
    assign response_shared1 = response_valid1 ? response_shared : 1'b0;
    assign response_data_valid0 = response_valid0 ? response_data_valid : 1'b0;
    assign response_data_valid1 = response_valid1 ? response_data_valid : 1'b0;
    assign response_data0 = response_valid0 ? response_data : 16'h0000;
    assign response_data1 = response_valid1 ? response_data : 16'h0000;

    assign snoop_valid = (state == STATE_SNOOP);
    assign snoop_type = pending_type;
    assign snoop_address = pending_address;
    assign snoop_requester_id = requester1;

    // Every writeback is a full-word write to the aligned snooped address.
    assign writeback_valid = (state == STATE_WRITEBACK_REQ);
    assign writeback_address = writeback_address_register;
    assign writeback_data = writeback_data_register;
    assign writeback_response_ready = (state == STATE_WRITEBACK_RSP);

    always @(posedge clk) begin
        if (reset) begin
            state <= STATE_IDLE;
            prefer_requester1 <= 1'b0;
            requester1 <= 1'b0;
            pending_type <= BUS_RD;
            pending_address <= 16'h0000;
            response_shared <= 1'b0;
            response_data_valid <= 1'b0;
            response_data <= 16'h0000;
            peer_hit <= 1'b0;
            peer_state <= 2'b00;
            peer_dirty <= 1'b0;
            peer_data <= 16'h0000;
            writeback_address_register <= 16'h0000;
            writeback_data_register <= 16'h0000;
            grant_count0 <= 32'd0;
            grant_count1 <= 32'd0;
        end else begin
            case (state)
                STATE_IDLE: begin
                    if (grant_valid) begin
                        requester1 <= grant_requester1;
                        if (grant_requester1) begin
                            pending_type <= request_type1;
                            pending_address <= {request_address1[15:1], 1'b0};
                            grant_count1 <= grant_count1 + 1'b1;
                        end else begin
                            pending_type <= request_type0;
                            pending_address <= {request_address0[15:1], 1'b0};
                            grant_count0 <= grant_count0 + 1'b1;
                        end
                        prefer_requester1 <= !grant_requester1;
                        state <= STATE_SNOOP;
                    end
                end

                STATE_SNOOP: begin
                    if (snoop_ready0 && snoop_ready1) begin
                        peer_hit <= selected_peer_hit;
                        peer_state <= selected_peer_state;
                        peer_dirty <= selected_peer_dirty;
                        peer_data <= selected_peer_data;
                        response_shared <= selected_peer_hit;
                        response_data_valid <= 1'b0;
                        response_data <= 16'h0000;

                        if (selected_peer_dirty && (pending_type == BUS_RD)) begin
                            // BusRd makes M become S. Commit its dirty value to
                            // memory before granting a clean shared response.
                            writeback_address_register <= pending_address;
                            writeback_data_register <= selected_peer_data;
                            response_shared <= 1'b1;
                            response_data_valid <= 1'b1;
                            response_data <= selected_peer_data;
                            state <= STATE_WRITEBACK_REQ;
                        end else if (selected_peer_dirty &&
                                     (pending_type == BUS_UPGR)) begin
                            // Defensive handling for an illegal M+S stable
                            // combination. Preserve the dirty peer word first.
                            writeback_address_register <= pending_address;
                            writeback_data_register <= selected_peer_data;
                            state <= STATE_WRITEBACK_REQ;
                        end else begin
                            if (selected_peer_dirty && (pending_type == BUS_RDX)) begin
                                response_data_valid <= 1'b1;
                                response_data <= selected_peer_data;
                            end
                            state <= STATE_RESPONSE;
                        end
                    end
                end

                STATE_WRITEBACK_REQ: begin
                    if (writeback_valid && writeback_ready)
                        state <= STATE_WRITEBACK_RSP;
                end

                STATE_WRITEBACK_RSP: begin
                    if (writeback_response_valid && writeback_response_ready) begin
                        // BusRd forwards the dirty word. BusUpgr's requester
                        // performs a full-word store after ownership is granted.
                        if (pending_type == BUS_UPGR) begin
                            response_data_valid <= 1'b0;
                            response_data <= 16'h0000;
                        end
                        state <= STATE_RESPONSE;
                    end
                end

                STATE_RESPONSE: begin
                    if ((!requester1 && response_ready0) ||
                        (requester1 && response_ready1)) begin
                        state <= STATE_IDLE;
                    end
                end

                default: state <= STATE_IDLE;
            endcase
        end
    end

endmodule
