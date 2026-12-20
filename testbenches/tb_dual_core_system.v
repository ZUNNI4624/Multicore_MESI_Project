`timescale 1ns/1ps

module tb_dual_core_system;

    reg clk;
    reg reset;

    wire [15:0] core0_instruction_address;
    wire [15:0] core1_instruction_address;
    wire [15:0] core0_instruction_data;
    wire [15:0] core1_instruction_data;
    wire core0_data_request_valid;
    wire core0_data_request_ready;
    wire core0_data_request_write;
    wire [15:0] core0_data_address;
    wire [15:0] core0_data_write_data;
    wire [15:0] core0_data_read_data;
    wire core0_data_response_valid;
    wire core0_data_response_ready;
    wire core1_data_request_valid;
    wire core1_data_request_ready;
    wire core1_data_request_write;
    wire [15:0] core1_data_address;
    wire [15:0] core1_data_write_data;
    wire [15:0] core1_data_read_data;
    wire core1_data_response_valid;
    wire core1_data_response_ready;
    wire [15:0] core0_program_counter;
    wire [15:0] core1_program_counter;
    wire core0_halted;
    wire core1_halted;
    wire cache0_busy;
    wire cache1_busy;
    wire [31:0] cache0_accepted_count;
    wire [31:0] cache1_accepted_count;

    reg [15:0] core0_rom [0:31];
    reg [15:0] core1_rom [0:31];
    integer index;
    integer cycles;
    integer tests_run;
    integer tests_passed;
    integer tests_failed;
    reg [15:0] previous_core1_pc;
    reg core1_progress_during_core0_wait;
    reg core1_halted_during_core0_wait;

    assign core0_instruction_data = core0_rom[core0_instruction_address[5:1]];
    assign core1_instruction_data = core1_rom[core1_instruction_address[5:1]];

    dual_core_system dut (
        .clk(clk),
        .reset(reset),
        .core0_instruction_address(core0_instruction_address),
        .core0_instruction_data(core0_instruction_data),
        .core0_data_request_valid(core0_data_request_valid),
        .core0_data_request_ready(core0_data_request_ready),
        .core0_data_request_write(core0_data_request_write),
        .core0_data_address(core0_data_address),
        .core0_data_write_data(core0_data_write_data),
        .core0_data_read_data(core0_data_read_data),
        .core0_data_response_valid(core0_data_response_valid),
        .core0_data_response_ready(core0_data_response_ready),
        .core0_program_counter(core0_program_counter),
        .core0_halted(core0_halted),
        .core1_instruction_address(core1_instruction_address),
        .core1_instruction_data(core1_instruction_data),
        .core1_data_request_valid(core1_data_request_valid),
        .core1_data_request_ready(core1_data_request_ready),
        .core1_data_request_write(core1_data_request_write),
        .core1_data_address(core1_data_address),
        .core1_data_write_data(core1_data_write_data),
        .core1_data_read_data(core1_data_read_data),
        .core1_data_response_valid(core1_data_response_valid),
        .core1_data_response_ready(core1_data_response_ready),
        .core1_program_counter(core1_program_counter),
        .core1_halted(core1_halted)
    );

    // Separate cache stand-ins prove each core has an independent path.
    tb_cache_response #(
        .LATENCY(40),
        .LOAD_VALUE(16'hCAFE)
    ) core0_cache (
        .clk(clk), .reset(reset),
        .request_valid(core0_data_request_valid),
        .request_ready(core0_data_request_ready),
        .request_write(core0_data_request_write),
        .request_address(core0_data_address),
        .request_write_data(core0_data_write_data),
        .response_valid(core0_data_response_valid),
        .response_ready(core0_data_response_ready),
        .response_read_data(core0_data_read_data),
        .busy(cache0_busy),
        .accepted_count(cache0_accepted_count)
    );

    tb_cache_response #(
        .LATENCY(2),
        .LOAD_VALUE(16'h1234)
    ) core1_cache (
        .clk(clk), .reset(reset),
        .request_valid(core1_data_request_valid),
        .request_ready(core1_data_request_ready),
        .request_write(core1_data_request_write),
        .request_address(core1_data_address),
        .request_write_data(core1_data_write_data),
        .response_valid(core1_data_response_valid),
        .response_ready(core1_data_response_ready),
        .response_read_data(core1_data_read_data),
        .busy(cache1_busy),
        .accepted_count(cache1_accepted_count)
    );

    always #5 clk = ~clk;

    always @(posedge clk) begin
        if (reset) begin
            previous_core1_pc <= 16'h0000;
            core1_progress_during_core0_wait <= 1'b0;
            core1_halted_during_core0_wait <= 1'b0;
        end else begin
            if (cache0_busy && (core1_program_counter != previous_core1_pc))
                core1_progress_during_core0_wait <= 1'b1;
            if (cache0_busy && core1_halted)
                core1_halted_during_core0_wait <= 1'b1;
            previous_core1_pc <= core1_program_counter;
        end
    end

    task check_value;
        input [8*44-1:0] test_name;
        input [15:0] actual_value;
        input [15:0] expected_value;
        begin
            tests_run = tests_run + 1;
            if (actual_value === expected_value) begin
                tests_passed = tests_passed + 1;
                $display("PASS: %0s (value=%h)", test_name, actual_value);
            end else begin
                tests_failed = tests_failed + 1;
                $display("FAIL: %0s (expected=%h got=%h)",
                         test_name, expected_value, actual_value);
            end
        end
    endtask

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        tests_run = 0;
        tests_passed = 0;
        tests_failed = 0;
        previous_core1_pc = 16'h0000;
        core1_progress_during_core0_wait = 1'b0;
        core1_halted_during_core0_wait = 1'b0;

        for (index = 0; index < 32; index = index + 1) begin
            core0_rom[index] = 16'hF000;
            core1_rom[index] = 16'hF000;
        end

        // Core 0 performs a delayed load while Core 1 continues independently.
        core0_rom[0] = 16'h6205; // ADDI R1,R0,5
        core0_rom[1] = 16'h7400; // LD R2,0(R0)
        core0_rom[2] = 16'h0650; // ADD R3,R1,R2
        core0_rom[3] = 16'hF000; // Invalid opcode halts the core

        core1_rom[0] = 16'h6807; // ADDI R4,R0,7
        core1_rom[1] = 16'h6A08; // ADDI R5,R0,8
        core1_rom[2] = 16'h0D28; // ADD R6,R4,R5
        core1_rom[3] = 16'h6E09; // ADDI R7,R0,9
        core1_rom[4] = 16'hF000; // Invalid opcode halts the core

        repeat (2) @(posedge clk);
        #1;
        check_value("Reset sets Core 0 PC", core0_program_counter, 16'h0000);
        check_value("Reset sets Core 1 PC", core1_program_counter, 16'h0000);
        reset = 1'b0;

        cycles = 0;
        while ((!core0_halted || !core1_halted) && (cycles < 500)) begin
            @(posedge clk);
            #1;
            cycles = cycles + 1;
        end

        check_value("Core 0 completes independently", {15'b0, core0_halted}, 16'h0001);
        check_value("Core 1 completes independently", {15'b0, core1_halted}, 16'h0001);
        check_value("Core 0 load returned its private response",
                    dut.core0.register_file_instance.registers[2], 16'hCAFE);
        check_value("Core 0 resumes after delayed load",
                    dut.core0.register_file_instance.registers[3], 16'hCB03);
        check_value("Core 1 ADDI result A",
                    dut.core1.register_file_instance.registers[4], 16'h0007);
        check_value("Core 1 ADDI result B",
                    dut.core1.register_file_instance.registers[5], 16'h0008);
        check_value("Core 1 arithmetic result",
                    dut.core1.register_file_instance.registers[6], 16'h000F);
        check_value("Core 1 later instruction completed",
                    dut.core1.register_file_instance.registers[7], 16'h0009);
        check_value("Only Core 0 issued a cache request", cache0_accepted_count, 16'd1);
        check_value("Core 1 cache path stayed independent", cache1_accepted_count, 16'd0);
        check_value("Core 1 progressed while Core 0 waited",
                    {15'b0, core1_progress_during_core0_wait}, 16'h0001);
        check_value("Core 1 halted during Core 0 wait",
                    {15'b0, core1_halted_during_core0_wait}, 16'h0001);

        // A second synchronous reset restarts both cores independently.
        @(negedge clk);
        reset = 1'b1;
        @(posedge clk);
        #1;
        check_value("Reset restarts Core 0", core0_program_counter, 16'h0000);
        check_value("Reset restarts Core 1", core1_program_counter, 16'h0000);
        check_value("Reset clears Core 0 halted status", {15'b0, core0_halted}, 16'h0000);
        check_value("Reset clears Core 1 halted status", {15'b0, core1_halted}, 16'h0000);

        $display("\nDual core system test summary: %0d run, %0d passed, %0d failed.",
                 tests_run, tests_passed, tests_failed);
        if (tests_failed == 0)
            $display("OVERALL: PASS");
        else
            $display("OVERALL: FAIL");
        $finish;
    end

endmodule

// Test-only delayed cache responder used separately for each core.
module tb_cache_response #(
    parameter integer LATENCY = 4,
    parameter [15:0] LOAD_VALUE = 16'h0000
) (
    input clk,
    input reset,
    input request_valid,
    output wire request_ready,
    input request_write,
    input [15:0] request_address,
    input [15:0] request_write_data,
    output wire response_valid,
    input response_ready,
    output reg [15:0] response_read_data,
    output wire busy,
    output reg [31:0] accepted_count
);

    reg active;
    reg response_valid_register;
    reg [31:0] latency_count;
    reg [15:0] saved_address;
    reg [15:0] saved_write_data;
    reg saved_write;

    assign request_ready = !active && !response_valid_register;
    assign response_valid = response_valid_register;
    assign busy = active || response_valid_register;

    always @(posedge clk) begin
        if (reset) begin
            active <= 1'b0;
            response_valid_register <= 1'b0;
            response_read_data <= 16'h0000;
            latency_count <= 0;
            saved_address <= 16'h0000;
            saved_write_data <= 16'h0000;
            saved_write <= 1'b0;
            accepted_count <= 0;
        end else begin
            if (request_valid && request_ready) begin
                active <= 1'b1;
                latency_count <= LATENCY;
                saved_address <= request_address;
                saved_write_data <= request_write_data;
                saved_write <= request_write;
                accepted_count <= accepted_count + 1'b1;
            end

            if (active) begin
                if (latency_count == 0) begin
                    active <= 1'b0;
                    response_valid_register <= 1'b1;
                    response_read_data <= saved_write ? 16'h0000 : LOAD_VALUE;
                end else begin
                    latency_count <= latency_count - 1'b1;
                end
            end

            if (response_valid_register && response_ready)
                response_valid_register <= 1'b0;
        end
    end

endmodule
