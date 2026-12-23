`timescale 1ns/1ps

// Three-client, one-transaction-at-a-time controller for the two private
// caches and shared_bus dirty writebacks. It uses port 0 of shared_main_memory;
// port 1 is tied off because this controller intentionally serializes all
// transactions so the original client response can be tracked unambiguously.
module memory_controller #(
    parameter integer MEM_WORDS = 256,
    parameter integer RESPONSE_LATENCY = 2
) (
    input clk,
    input reset,

    // Cache 0 lower-level request/response interface.
    input         cache0_request_valid,
    output wire   cache0_request_ready,
    input         cache0_request_write,
    input  [15:0] cache0_address,
    input  [15:0] cache0_write_data,
    output wire   cache0_response_valid,
    input         cache0_response_ready,
    output wire [15:0] cache0_read_data,

    // Cache 1 lower-level request/response interface.
    input         cache1_request_valid,
    output wire   cache1_request_ready,
    input         cache1_request_write,
    input  [15:0] cache1_address,
    input  [15:0] cache1_write_data,
    output wire   cache1_response_valid,
    input         cache1_response_ready,
    output wire [15:0] cache1_read_data,

    // Dirty writeback command/response interface from shared_bus.
    // The command is always a full-word write.
    input         writeback_valid,
    output wire   writeback_ready,
    input  [15:0] writeback_address,
    input  [15:0] writeback_data,
    output wire   writeback_response_valid,
    input         writeback_response_ready,

    // Completed backing-memory transactions, counted on memory response
    // handshakes (one total increment per accepted/returned transaction).
    output reg [31:0] memory_read_count,
    output reg [31:0] memory_write_count,
    output reg [31:0] memory_transaction_count
);

    localparam [1:0] CLIENT_CACHE0 = 2'd0;
    localparam [1:0] CLIENT_CACHE1 = 2'd1;
    localparam [1:0] CLIENT_BUS    = 2'd2;

    localparam [1:0] STATE_IDLE          = 2'd0;
    localparam [1:0] STATE_MEMORY_REQ    = 2'd1;
    localparam [1:0] STATE_MEMORY_WAIT   = 2'd2;
    localparam [1:0] STATE_CLIENT_RESP   = 2'd3;

    reg [1:0] state;
    reg [1:0] round_robin_start;
    reg [1:0] selected_client;
    reg [1:0] pending_client;
    reg pending_write;
    reg [15:0] pending_address;
    reg [15:0] pending_write_data;
    reg [15:0] response_data;

    reg grant_valid;
    reg [1:0] grant_client;

    wire memory_request_ready0;
    wire memory_response_valid0;
    wire [15:0] memory_response_data0;

    always @(*) begin
        grant_valid = 1'b0;
        grant_client = CLIENT_CACHE0;

        case (round_robin_start)
            CLIENT_CACHE0: begin
                if (cache0_request_valid) begin
                    grant_valid = 1'b1;
                    grant_client = CLIENT_CACHE0;
                end else if (cache1_request_valid) begin
                    grant_valid = 1'b1;
                    grant_client = CLIENT_CACHE1;
                end else if (writeback_valid) begin
                    grant_valid = 1'b1;
                    grant_client = CLIENT_BUS;
                end
            end
            CLIENT_CACHE1: begin
                if (cache1_request_valid) begin
                    grant_valid = 1'b1;
                    grant_client = CLIENT_CACHE1;
                end else if (writeback_valid) begin
                    grant_valid = 1'b1;
                    grant_client = CLIENT_BUS;
                end else if (cache0_request_valid) begin
                    grant_valid = 1'b1;
                    grant_client = CLIENT_CACHE0;
                end
            end
            default: begin
                if (writeback_valid) begin
                    grant_valid = 1'b1;
                    grant_client = CLIENT_BUS;
                end else if (cache0_request_valid) begin
                    grant_valid = 1'b1;
                    grant_client = CLIENT_CACHE0;
                end else if (cache1_request_valid) begin
                    grant_valid = 1'b1;
                    grant_client = CLIENT_CACHE1;
                end
            end
        endcase
    end

    assign cache0_request_ready = (state == STATE_IDLE) && grant_valid &&
                                  (grant_client == CLIENT_CACHE0) && !reset;
    assign cache1_request_ready = (state == STATE_IDLE) && grant_valid &&
                                  (grant_client == CLIENT_CACHE1) && !reset;
    assign writeback_ready = (state == STATE_IDLE) && grant_valid &&
                             (grant_client == CLIENT_BUS) && !reset;

    assign cache0_response_valid = (state == STATE_CLIENT_RESP) &&
                                   (pending_client == CLIENT_CACHE0);
    assign cache1_response_valid = (state == STATE_CLIENT_RESP) &&
                                   (pending_client == CLIENT_CACHE1);
    assign writeback_response_valid = (state == STATE_CLIENT_RESP) &&
                                      (pending_client == CLIENT_BUS);
    assign cache0_read_data = cache0_response_valid ? response_data : 16'h0000;
    assign cache1_read_data = cache1_response_valid ? response_data : 16'h0000;

    // The backing memory is itself a two-port module with a round-robin
    // arbiter. This controller uses its port 0 and ties port 1 inactive.
    shared_main_memory #(
        .MEM_WORDS(MEM_WORDS),
        .RESPONSE_LATENCY(RESPONSE_LATENCY)
    ) backing_memory (
        .clk(clk),
        .reset(reset),
        .request_valid0(state == STATE_MEMORY_REQ),
        .request_ready0(memory_request_ready0),
        .request_write0(pending_write),
        .request_address0(pending_address),
        .request_write_data0(pending_write_data),
        .response_valid0(memory_response_valid0),
        .response_ready0(state == STATE_MEMORY_WAIT),
        .response_read_data0(memory_response_data0),
        .request_valid1(1'b0),
        .request_ready1(),
        .request_write1(1'b0),
        .request_address1(16'h0000),
        .request_write_data1(16'h0000),
        .response_valid1(),
        .response_ready1(1'b0),
        .response_read_data1()
    );

    always @(posedge clk) begin
        if (reset) begin
            state <= STATE_IDLE;
            round_robin_start <= CLIENT_CACHE0;
            selected_client <= CLIENT_CACHE0;
            pending_client <= CLIENT_CACHE0;
            pending_write <= 1'b0;
            pending_address <= 16'h0000;
            pending_write_data <= 16'h0000;
            response_data <= 16'h0000;
            memory_read_count <= 32'd0;
            memory_write_count <= 32'd0;
            memory_transaction_count <= 32'd0;
        end else begin
            case (state)
                STATE_IDLE: begin
                    if (grant_valid) begin
                        selected_client <= grant_client;
                        pending_client <= grant_client;
                        case (grant_client)
                            CLIENT_CACHE0: begin
                                pending_write <= cache0_request_write;
                                pending_address <= cache0_address;
                                pending_write_data <= cache0_write_data;
                            end
                            CLIENT_CACHE1: begin
                                pending_write <= cache1_request_write;
                                pending_address <= cache1_address;
                                pending_write_data <= cache1_write_data;
                            end
                            default: begin
                                pending_write <= 1'b1;
                                pending_address <= writeback_address;
                                pending_write_data <= writeback_data;
                            end
                        endcase

                        if (grant_client == CLIENT_BUS)
                            round_robin_start <= CLIENT_CACHE0;
                        else
                            round_robin_start <= grant_client + 1'b1;

                        state <= STATE_MEMORY_REQ;
                    end
                end

                STATE_MEMORY_REQ: begin
                    // The captured request fields remain unchanged until the
                    // backing memory accepts the request.
                    if (memory_request_ready0)
                        state <= STATE_MEMORY_WAIT;
                end

                STATE_MEMORY_WAIT: begin
                    if (memory_response_valid0) begin
                        response_data <= memory_response_data0;
                        if (pending_write)
                            memory_write_count <= memory_write_count + 1'b1;
                        else
                            memory_read_count <= memory_read_count + 1'b1;
                        memory_transaction_count <= memory_transaction_count + 1'b1;
                        state <= STATE_CLIENT_RESP;
                    end
                end

                STATE_CLIENT_RESP: begin
                    if ((pending_client == CLIENT_CACHE0 && cache0_response_ready) ||
                        (pending_client == CLIENT_CACHE1 && cache1_response_ready) ||
                        (pending_client == CLIENT_BUS && writeback_response_ready))
                        state <= STATE_IDLE;
                end

                default: begin
                    state <= STATE_IDLE;
                end
            endcase
        end
    end

endmodule
