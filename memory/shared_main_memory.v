`timescale 1ns/1ps

// Single-ported shared 16-bit memory with two independent cache/controller
// request-response ports. Requests use byte addresses; address bit 0 is ignored.
// The arbiter is round-robin and accepts one transaction at a time. Each port
// must hold request fields stable until request_ready, then hold response_ready
// when it is ready to consume the matching response.
module shared_main_memory #(
    parameter integer MEM_WORDS = 256,
    parameter integer RESPONSE_LATENCY = 2
) (
    input clk,
    input reset,

    input         request_valid0,
    output wire   request_ready0,
    input         request_write0,
    input  [15:0] request_address0,
    input  [15:0] request_write_data0,
    output wire   response_valid0,
    input         response_ready0,
    output wire [15:0] response_read_data0,

    input         request_valid1,
    output wire   request_ready1,
    input         request_write1,
    input  [15:0] request_address1,
    input  [15:0] request_write_data1,
    output wire   response_valid1,
    input         response_ready1,
    output wire [15:0] response_read_data1
);

    localparam [1:0] STATE_IDLE     = 2'b00;
    localparam [1:0] STATE_WAIT     = 2'b01;
    localparam [1:0] STATE_RESPONSE = 2'b10;

    reg [15:0] memory [0:MEM_WORDS-1];
    reg [1:0] state;
    reg prefer_port1;
    reg response_port1;
    reg pending_write;
    reg [15:0] pending_address;
    reg [15:0] pending_write_data;
    reg [15:0] response_data;
    reg [31:0] latency_count;

    reg grant_valid;
    reg grant_port1;
    integer index;

    // If both ports request together, grant the round-robin preference.
    always @(*) begin
        grant_valid = 1'b0;
        grant_port1 = 1'b0;

        if (request_valid0 && request_valid1) begin
            grant_valid = 1'b1;
            grant_port1 = prefer_port1;
        end else if (request_valid0) begin
            grant_valid = 1'b1;
            grant_port1 = 1'b0;
        end else if (request_valid1) begin
            grant_valid = 1'b1;
            grant_port1 = 1'b1;
        end
    end

    assign request_ready0 = (state == STATE_IDLE) && grant_valid && !grant_port1;
    assign request_ready1 = (state == STATE_IDLE) && grant_valid && grant_port1;

    assign response_valid0 = (state == STATE_RESPONSE) && !response_port1;
    assign response_valid1 = (state == STATE_RESPONSE) && response_port1;
    assign response_read_data0 = response_valid0 ? response_data : 16'h0000;
    assign response_read_data1 = response_valid1 ? response_data : 16'h0000;

    // Memory powers up to zero. Reset clears controller state and cancels any
    // pending request, while preserving stored memory contents.
    initial begin
        for (index = 0; index < MEM_WORDS; index = index + 1)
            memory[index] = 16'h0000;
    end

    always @(posedge clk) begin
        if (reset) begin
            state               <= STATE_IDLE;
            prefer_port1        <= 1'b0;
            response_port1      <= 1'b0;
            pending_write       <= 1'b0;
            pending_address     <= 16'h0000;
            pending_write_data  <= 16'h0000;
            response_data       <= 16'h0000;
            latency_count       <= 32'd0;
        end else begin
            case (state)
                STATE_IDLE: begin
                    if (grant_valid) begin
                        response_port1 <= grant_port1;
                        pending_write <= grant_port1 ? request_write1 : request_write0;
                        pending_address <= grant_port1 ? request_address1 : request_address0;
                        pending_write_data <= grant_port1 ? request_write_data1 : request_write_data0;
                        prefer_port1 <= !grant_port1;
                        if (RESPONSE_LATENCY > 0)
                            latency_count <= RESPONSE_LATENCY - 1;
                        else
                            latency_count <= 0;
                        state <= STATE_WAIT;
                    end
                end

                STATE_WAIT: begin
                    if (latency_count != 0) begin
                        latency_count <= latency_count - 1'b1;
                    end else begin
                        if (pending_write) begin
                            if (pending_address[15:1] < MEM_WORDS)
                                memory[pending_address[15:1]] <= pending_write_data;
                            response_data <= 16'h0000;
                        end else if (pending_address[15:1] < MEM_WORDS) begin
                            response_data <= memory[pending_address[15:1]];
                        end else begin
                            response_data <= 16'h0000;
                        end
                        state <= STATE_RESPONSE;
                    end
                end

                STATE_RESPONSE: begin
                    if ((!response_port1 && response_ready0) ||
                        (response_port1 && response_ready1)) begin
                        state <= STATE_IDLE;
                    end
                end

                default: begin
                    state <= STATE_IDLE;
                end
            endcase
        end
    end

endmodule
