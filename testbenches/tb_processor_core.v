`timescale 1ns/1ps

module tb_processor_core;

    reg clk;
    reg reset;

    wire [15:0] instruction_address;
    wire [15:0] instruction_memory_data;
    wire data_request_valid;
    wire data_request_ready;
    wire data_request_write;
    wire [15:0] data_address;
    wire [15:0] data_write_data;
    reg  [15:0] data_read_data;
    wire data_response_valid;
    wire data_response_ready;
    wire [15:0] program_counter;
    wire halted;

    reg [15:0] instruction_rom [0:31];
    reg [15:0] data_memory [0:127];

    reg cache_busy;
    reg cache_response_valid;
    reg cache_pending_write;
    reg [15:0] cache_pending_address;
    reg [15:0] cache_pending_write_data;
    integer cache_latency;
    integer request_count;
    integer load_request_count;
    integer store_request_count;
    integer stability_errors;
    integer test_count;
    integer passed_count;
    integer failed_count;
    integer cycles;
    integer index;

    assign instruction_memory_data = instruction_rom[instruction_address[5:1]];
    assign data_request_ready = !cache_busy && !cache_response_valid;
    assign data_response_valid = cache_response_valid;

    processor_core dut (
        .clk(clk),
        .reset(reset),
        .instruction_address(instruction_address),
        .instruction_memory_data(instruction_memory_data),
        .data_request_valid(data_request_valid),
        .data_request_ready(data_request_ready),
        .data_request_write(data_request_write),
        .data_address(data_address),
        .data_write_data(data_write_data),
        .data_read_data(data_read_data),
        .data_response_valid(data_response_valid),
        .data_response_ready(data_response_ready),
        .program_counter(program_counter),
        .halted(halted)
    );

    always #5 clk = ~clk;

    // A small cache-like responder accepts each request, waits three cycles,
    // then returns a response. Address and write data are checked for stability.
    always @(posedge clk) begin
        if (reset) begin
            cache_busy               <= 1'b0;
            cache_response_valid     <= 1'b0;
            cache_pending_write      <= 1'b0;
            cache_pending_address    <= 16'h0000;
            cache_pending_write_data <= 16'h0000;
            data_read_data           <= 16'h0000;
            cache_latency            <= 0;
            request_count            <= 0;
            load_request_count       <= 0;
            store_request_count      <= 0;
            stability_errors         <= 0;
        end else begin
            if (data_request_valid && data_request_ready) begin
                cache_busy               <= 1'b1;
                cache_pending_write      <= data_request_write;
                cache_pending_address    <= data_address;
                cache_pending_write_data <= data_write_data;
                cache_latency            <= 2;
                request_count            <= request_count + 1;
                if (data_request_write)
                    store_request_count <= store_request_count + 1;
                else
                    load_request_count <= load_request_count + 1;
            end

            if (cache_busy || cache_response_valid) begin
                if ((data_address !== cache_pending_address) ||
                    (data_request_write !== cache_pending_write) ||
                    (data_write_data !== cache_pending_write_data))
                    stability_errors <= stability_errors + 1;

                if (cache_latency == 0) begin
                    if (cache_pending_write) begin
                        data_memory[cache_pending_address[7:1]] <=
                            cache_pending_write_data;
                        data_read_data <= 16'h0000;
                    end else begin
                        data_read_data <= data_memory[cache_pending_address[7:1]];
                    end
                    cache_response_valid <= 1'b1;
                    cache_busy <= 1'b0;
                end else begin
                    cache_latency <= cache_latency - 1;
                end
            end

            if (cache_response_valid && data_response_ready)
                cache_response_valid <= 1'b0;
        end
    end

    task check_value;
        input [8*40-1:0] test_name;
        input [15:0] actual_value;
        input [15:0] expected_value;
        begin
            test_count = test_count + 1;
            if (actual_value === expected_value) begin
                passed_count = passed_count + 1;
                $display("PASS: %0s (value=%h)", test_name, actual_value);
            end else begin
                failed_count = failed_count + 1;
                $display("FAIL: %0s (expected=%h got=%h)",
                         test_name, expected_value, actual_value);
            end
        end
    endtask

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        data_read_data = 16'h0000;
        cache_busy = 1'b0;
        cache_response_valid = 1'b0;
        cache_pending_write = 1'b0;
        cache_pending_address = 16'h0000;
        cache_pending_write_data = 16'h0000;
        cache_latency = 0;
        request_count = 0;
        load_request_count = 0;
        store_request_count = 0;
        stability_errors = 0;
        test_count = 0;
        passed_count = 0;
        failed_count = 0;

        for (index = 0; index < 32; index = index + 1)
            instruction_rom[index] = 16'hF000;
        for (index = 0; index < 128; index = index + 1)
            data_memory[index] = 16'h0000;

        // ADDI R1,R0,5; ADDI R2,R0,3; ADD R3,R1,R2; SUB R4,R1,R2
        instruction_rom[0]  = 16'h6205;
        instruction_rom[1]  = 16'h6403;
        instruction_rom[2]  = 16'h0650;
        instruction_rom[3]  = 16'h1850;
        // AND R5,R1,R2; OR R6,R1,R2; XOR R7,R1,R2; NOT R1,R2
        instruction_rom[4]  = 16'h2A50;
        instruction_rom[5]  = 16'h3C50;
        instruction_rom[6]  = 16'h4E50;
        instruction_rom[7]  = 16'h5280;
        // Attempt to write R0, then store AND, ADD, and SUB results.
        instruction_rom[8]  = 16'h6009;
        instruction_rom[9]  = 16'h8A04;
        instruction_rom[10] = 16'h8600;
        instruction_rom[11] = 16'h8802;
        // Load ADD result; taken BEQ skips words 14 and 15.
        instruction_rom[12] = 16'h7800;
        instruction_rom[13] = 16'h98C2;
        instruction_rom[14] = 16'h6A3F;
        instruction_rom[15] = 16'h6C3F;
        // JMP skips word 17; then set R5 to 9 and halt on invalid opcode.
        instruction_rom[16] = 16'hA012;
        instruction_rom[17] = 16'h6E3F;
        instruction_rom[18] = 16'h6A09;
        instruction_rom[19] = 16'hF000;

        repeat (2) @(posedge clk);
        #1;
        reset = 1'b0;

        cycles = 0;
        while (!halted && (cycles < 1000)) begin
            @(posedge clk);
            #1;
            cycles = cycles + 1;
        end

        if (!halted) begin
            test_count = test_count + 1;
            failed_count = failed_count + 1;
            $display("FAIL: Core did not halt before timeout");
        end else begin
            test_count = test_count + 1;
            passed_count = passed_count + 1;
            $display("PASS: Core reached invalid-opcode halt state");
        end

        // Check architectural register values, including R0 protection.
        check_value("R0 remains hardwired to zero",
                    dut.register_file_instance.read_data_a, 16'h0000);
        check_value("NOT result in R1", dut.register_file_instance.registers[1], 16'hFFFC);
        check_value("ADDI result in R2", dut.register_file_instance.registers[2], 16'h0003);
        check_value("ADD result in R3", dut.register_file_instance.registers[3], 16'h0008);
        check_value("LD result in R4", dut.register_file_instance.registers[4], 16'h0008);
        check_value("Branch and jump targets in R5",
                    dut.register_file_instance.registers[5], 16'h0009);
        check_value("OR result and branch skip in R6",
                    dut.register_file_instance.registers[6], 16'h0007);
        check_value("XOR result and jump skip in R7",
                    dut.register_file_instance.registers[7], 16'h0006);

        // Data memory is byte addressed and contains 16-bit words.
        check_value("ST stored ADD result at address 0", data_memory[0], 16'h0008);
        check_value("ST stored SUB result at address 2", data_memory[1], 16'h0002);
        check_value("ST stored AND result at address 4", data_memory[2], 16'h0001);

        check_value("Four memory requests completed", request_count, 16'd4);
        check_value("One load request completed", load_request_count, 16'd1);
        check_value("Three store requests completed", store_request_count, 16'd3);
        check_value("Memory request fields remained stable", stability_errors, 16'd0);

        $display("\nProcessor core test summary: %0d run, %0d passed, %0d failed.",
                 test_count, passed_count, failed_count);
        if (failed_count == 0)
            $display("OVERALL: PASS");
        else
            $display("OVERALL: FAIL");

        $finish;
    end

endmodule
