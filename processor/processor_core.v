`timescale 1ns/1ps

// Multi-cycle processor core. Instruction memory and the private cache are
// external so two cores can use separate instruction memories and caches.
module processor_core #(
    parameter [15:0] RESET_PC = 16'h0000
) (
    input         clk,
    input         reset,

    // Combinational instruction-memory interface.
    output wire [15:0] instruction_address,
    input  [15:0] instruction_memory_data,

    // Decoupled request/response interface for a private data cache.
    output wire       data_request_valid,
    input             data_request_ready,
    output wire       data_request_write,
    output wire [15:0] data_address,
    output wire [15:0] data_write_data,
    input  [15:0] data_read_data,
    input             data_response_valid,
    output wire       data_response_ready,

    // Status signals useful to the system and testbench.
    output wire [15:0] program_counter,
    output wire        halted,
    output reg [31:0]  execution_cycle_count
);

    localparam [3:0] STATE_FETCH       = 4'd0;
    localparam [3:0] STATE_DECODE      = 4'd1;
    localparam [3:0] STATE_EXECUTE     = 4'd2;
    localparam [3:0] STATE_MEMORY_WAIT = 4'd3;
    localparam [3:0] STATE_WRITEBACK   = 4'd4;
    localparam [3:0] STATE_PC_UPDATE   = 4'd5;
    localparam [3:0] STATE_HALTED      = 4'd6;

    reg [3:0] state;
    reg [15:0] instruction_register;
    reg [15:0] operand_a_register;
    reg [15:0] operand_b_register;
    reg [15:0] alu_result_register;
    reg        branch_taken_register;

    // Instruction fetch and decoder wires.
    wire [15:0] fetch_pc;
    wire [15:0] fetched_instruction;
    wire        fetch_enable;
    wire        fetch_branch_enable;
    wire        fetch_jump_enable;

    wire [3:0] opcode;
    wire [2:0] rd;
    wire [2:0] rs1;
    wire [2:0] rs2;
    wire [5:0] immediate;
    wire [15:0] sign_extended_immediate;
    wire [11:0] jump_target;
    wire [1:0] instruction_format;
    wire instruction_valid;

    // Control-unit signals.
    wire [3:0] alu_control;
    wire reg_write;
    wire mem_read;
    wire mem_write;
    wire branch;
    wire jump;
    wire alu_src_immediate;
    wire mem_to_reg;
    wire opcode_valid;

    // Register file and ALU signals.
    wire [15:0] register_read_a;
    wire [15:0] register_read_b;
    wire [15:0] alu_operand_b;
    wire [15:0] alu_result;
    wire alu_zero;
    wire register_write_enable;
    wire [15:0] register_write_data;

    // LSU signals and cache protocol bridge.
    wire lsu_start;
    wire [15:0] lsu_effective_address;
    wire [15:0] lsu_memory_address;
    wire lsu_read_enable;
    wire lsu_write_enable;
    wire [15:0] lsu_write_data;
    wire [15:0] lsu_load_data;
    wire lsu_busy;
    wire lsu_done;
    wire lsu_memory_ready;
    wire lsu_request_active;
    reg  data_request_accepted;

    assign program_counter = fetch_pc;
    assign halted = (state == STATE_HALTED);

    // Keep the PC on the current instruction until that instruction finishes.
    // The PC update state advances sequentially or selects the branch/jump.
    assign fetch_enable = (state == STATE_PC_UPDATE);
    assign fetch_branch_enable = (state == STATE_PC_UPDATE) && branch;
    assign fetch_jump_enable = (state == STATE_PC_UPDATE) && jump;

    instruction_fetch #(
        .RESET_PC(RESET_PC)
    ) instruction_fetch_unit (
        .clk(clk),
        .reset(reset),
        .enable(fetch_enable),
        .branch_enable(fetch_branch_enable),
        .branch_condition_met(branch_taken_register),
        .branch_offset(sign_extended_immediate),
        .jump_enable(fetch_jump_enable),
        .jump_target(jump_target),
        .instruction_memory_data(instruction_memory_data),
        .pc(fetch_pc),
        .instruction_address(instruction_address),
        .instruction(fetched_instruction)
    );

    instruction_decoder instruction_decoder_unit (
        .instruction(instruction_register),
        .opcode(opcode),
        .rd(rd),
        .rs1(rs1),
        .rs2(rs2),
        .immediate(immediate),
        .sign_extended_immediate(sign_extended_immediate),
        .jump_target(jump_target),
        .instruction_format(instruction_format),
        .instruction_valid(instruction_valid)
    );

    control_unit control_unit_instance (
        .instruction_opcode(opcode),
        .alu_control(alu_control),
        .reg_write(reg_write),
        .mem_read(mem_read),
        .mem_write(mem_write),
        .branch(branch),
        .jump(jump),
        .alu_src_immediate(alu_src_immediate),
        .mem_to_reg(mem_to_reg),
        .opcode_valid(opcode_valid)
    );

    register_file register_file_instance (
        .clk(clk),
        .reset(reset),
        .read_addr_a(rs1),
        .read_addr_b(rs2),
        .read_data_a(register_read_a),
        .read_data_b(register_read_b),
        .write_enable(register_write_enable),
        .write_addr(rd),
        .write_data(register_write_data)
    );

    assign register_write_enable =
        (state == STATE_WRITEBACK) && reg_write && instruction_valid && opcode_valid;
    assign register_write_data = mem_to_reg ? lsu_load_data : alu_result_register;

    assign alu_operand_b = alu_src_immediate ? sign_extended_immediate : operand_b_register;

    alu alu_unit (
        .operand_a(operand_a_register),
        .operand_b(alu_operand_b),
        .alu_control(alu_control),
        .result(alu_result),
        .zero(alu_zero)
    );

    assign lsu_start = (state == STATE_EXECUTE) && (mem_read || mem_write) &&
                       instruction_valid && opcode_valid;

    load_store_unit load_store_unit_instance (
        .clk(clk),
        .reset(reset),
        .start(lsu_start),
        .mem_read(mem_read),
        .mem_write(mem_write),
        .base_address(operand_a_register),
        .sign_extended_immediate(sign_extended_immediate),
        .store_data(operand_b_register),
        .memory_ready(lsu_memory_ready),
        .memory_read_data(data_read_data),
        .effective_address(lsu_effective_address),
        .memory_address(lsu_memory_address),
        .memory_read_enable(lsu_read_enable),
        .memory_write_enable(lsu_write_enable),
        .memory_write_data(lsu_write_data),
        .load_data(lsu_load_data),
        .busy(lsu_busy),
        .done(lsu_done)
    );

    // The LSU holds its request active and its fields stable through response.
    // This adapter presents a conventional request-ready/response-valid cache
    // interface and prevents reissuing a request after the cache accepts it.
    assign lsu_request_active = lsu_read_enable || lsu_write_enable;
    assign data_request_valid = lsu_request_active && !data_request_accepted;
    assign data_request_write = lsu_write_enable;
    assign data_address = lsu_memory_address;
    assign data_write_data = lsu_write_data;
    assign data_response_ready = lsu_request_active &&
        (data_request_accepted || (data_request_valid && data_request_ready));
    assign lsu_memory_ready = data_response_valid && data_response_ready;

    always @(posedge clk) begin
        if (reset) begin
            data_request_accepted <= 1'b0;
        end else if (!lsu_request_active) begin
            data_request_accepted <= 1'b0;
        end else if (data_request_valid && data_request_ready) begin
            data_request_accepted <= 1'b1;
        end
    end

    // Multi-cycle sequencing: fetch, decode, execute, optional memory wait,
    // optional register writeback, and finally update the PC.
    always @(posedge clk) begin
        if (reset) begin
            state                  <= STATE_FETCH;
            instruction_register   <= 16'h0000;
            operand_a_register     <= 16'h0000;
            operand_b_register     <= 16'h0000;
            alu_result_register    <= 16'h0000;
            branch_taken_register  <= 1'b0;
            execution_cycle_count  <= 32'd0;
        end else begin
            // Count each active core clock, including stalls, through the
            // cycle that transitions into HALTED. No cycles accrue afterward.
            if (state != STATE_HALTED)
                execution_cycle_count <= execution_cycle_count + 1'b1;

            case (state)
                STATE_FETCH: begin
                    instruction_register <= fetched_instruction;
                    state <= STATE_DECODE;
                end

                STATE_DECODE: begin
                    operand_a_register <= register_read_a;
                    operand_b_register <= register_read_b;
                    state <= STATE_EXECUTE;
                end

                STATE_EXECUTE: begin
                    if (!instruction_valid || !opcode_valid) begin
                        state <= STATE_HALTED;
                    end else if (mem_read || mem_write) begin
                        state <= STATE_MEMORY_WAIT;
                    end else if (branch) begin
                        branch_taken_register <= alu_zero;
                        state <= STATE_PC_UPDATE;
                    end else if (jump) begin
                        state <= STATE_PC_UPDATE;
                    end else if (reg_write) begin
                        alu_result_register <= alu_result;
                        state <= STATE_WRITEBACK;
                    end else begin
                        state <= STATE_PC_UPDATE;
                    end
                end

                STATE_MEMORY_WAIT: begin
                    if (lsu_done) begin
                        if (mem_read)
                            state <= STATE_WRITEBACK;
                        else
                            state <= STATE_PC_UPDATE;
                    end
                end

                STATE_WRITEBACK: begin
                    state <= STATE_PC_UPDATE;
                end

                STATE_PC_UPDATE: begin
                    branch_taken_register <= 1'b0;
                    state <= STATE_FETCH;
                end

                STATE_HALTED: begin
                    state <= STATE_HALTED;
                end

                default: begin
                    state <= STATE_HALTED;
                end
            endcase
        end
    end

endmodule
