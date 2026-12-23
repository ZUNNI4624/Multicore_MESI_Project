`timescale 1ns/1ps

module tb_multicore_mesi_system;

    localparam [1:0] BUS_RD = 2'b00;
    localparam [1:0] BUS_UPGR = 2'b10;
    localparam [1:0] MESI_I = 2'b00;
    localparam [1:0] MESI_S = 2'b01;
    localparam [1:0] MESI_M = 2'b11;

    reg clk;
    reg reset;
    wire [15:0] core0_pc;
    wire core0_halted;
    wire [15:0] core1_pc;
    wire core1_halted;
    wire system_done;
    wire [31:0] bus_grant_count0;
    wire [31:0] bus_grant_count1;
    wire [31:0] core0_cache_hit_count;
    wire [31:0] core0_cache_miss_count;
    wire [31:0] core1_cache_hit_count;
    wire [31:0] core1_cache_miss_count;
    wire [31:0] memory_read_count;
    wire [31:0] memory_write_count;
    wire [31:0] memory_transaction_count;
    wire [31:0] core0_execution_cycle_count;
    wire [31:0] core1_execution_cycle_count;
    wire [31:0] system_execution_cycle_count;

    integer tests_run;
    integer tests_passed;
    integer tests_failed;
    integer cycles;
    integer i;
    integer instruction_index;
    integer dirty_bus_writebacks;
    reg [31:0] reference_core0_cycles;
    reg [31:0] reference_core1_cycles;
    reg [31:0] reference_system_cycles;
    reg [31:0] reference_cache0_hits;
    reg [31:0] reference_cache0_misses;
    reg [31:0] reference_cache1_hits;
    reg [31:0] reference_cache1_misses;
    reg [31:0] reference_memory_reads;
    reg [31:0] reference_memory_writes;
    reg core0_invalidated_by_upgrade;
    reg core1_read_snooped_core0_m;
    reg core0_read_snooped_core1_m;

    multicore_mesi_system #(
        .CACHE_LINES(4),
        .MEM_WORDS(64),
        .MEMORY_RESPONSE_LATENCY(3)
    ) dut (
        .clk(clk), .reset(reset),
        .core0_program_counter(core0_pc), .core0_halted(core0_halted),
        .core1_program_counter(core1_pc), .core1_halted(core1_halted),
        .system_done(system_done),
        .bus_grant_count0(bus_grant_count0),
        .bus_grant_count1(bus_grant_count1),
        .core0_cache_hit_count(core0_cache_hit_count),
        .core0_cache_miss_count(core0_cache_miss_count),
        .core1_cache_hit_count(core1_cache_hit_count),
        .core1_cache_miss_count(core1_cache_miss_count),
        .memory_read_count(memory_read_count),
        .memory_write_count(memory_write_count),
        .memory_transaction_count(memory_transaction_count),
        .core0_execution_cycle_count(core0_execution_cycle_count),
        .core1_execution_cycle_count(core1_execution_cycle_count),
        .system_execution_cycle_count(system_execution_cycle_count)
    );

    always #5 clk = ~clk;

    function [15:0] encode_addi;
        input [2:0] destination;
        input [2:0] source;
        input [5:0] immediate;
        begin
            encode_addi = {4'h6, destination, source, immediate};
        end
    endfunction

    function [15:0] encode_load;
        input [2:0] destination;
        input [2:0] base;
        input [5:0] offset;
        begin
            encode_load = {4'h7, destination, base, offset};
        end
    endfunction

    function [15:0] encode_store;
        input [2:0] source;
        input [2:0] base;
        input [5:0] offset;
        begin
            encode_store = {4'h8, source, base, offset};
        end
    endfunction

    task check_bit;
        input [8*72-1:0] name;
        input actual_value;
        input expected_value;
        begin
            tests_run = tests_run + 1;
            if (actual_value === expected_value) begin
                tests_passed = tests_passed + 1;
                $display("PASS: %0s", name);
            end else begin
                tests_failed = tests_failed + 1;
                $display("FAIL: %0s (expected=%b got=%b)",
                         name, expected_value, actual_value);
            end
        end
    endtask

    task check_word;
        input [8*72-1:0] name;
        input [15:0] actual_value;
        input [15:0] expected_value;
        begin
            tests_run = tests_run + 1;
            if (actual_value === expected_value) begin
                tests_passed = tests_passed + 1;
                $display("PASS: %0s (value=%h)", name, actual_value);
            end else begin
                tests_failed = tests_failed + 1;
                $display("FAIL: %0s (expected=%h got=%h)",
                         name, expected_value, actual_value);
            end
        end
    endtask

    always @(posedge clk) begin
        if (reset) begin
            dirty_bus_writebacks <= 0;
            core0_invalidated_by_upgrade <= 1'b0;
            core1_read_snooped_core0_m <= 1'b0;
            core0_read_snooped_core1_m <= 1'b0;
            reference_core0_cycles <= 32'd0;
            reference_core1_cycles <= 32'd0;
            reference_system_cycles <= 32'd0;
            reference_cache0_hits <= 32'd0;
            reference_cache0_misses <= 32'd0;
            reference_cache1_hits <= 32'd0;
            reference_cache1_misses <= 32'd0;
            reference_memory_reads <= 32'd0;
            reference_memory_writes <= 32'd0;
        end else begin
            if (!core0_halted)
                reference_core0_cycles <= reference_core0_cycles + 1'b1;
            if (!core1_halted)
                reference_core1_cycles <= reference_core1_cycles + 1'b1;
            if (!system_done)
                reference_system_cycles <= reference_system_cycles + 1'b1;

            if (dut.cpu_request_valid0 && dut.cpu_request_ready0) begin
                if (dut.private_cache0.cpu_line_hit)
                    reference_cache0_hits <= reference_cache0_hits + 1'b1;
                else
                    reference_cache0_misses <= reference_cache0_misses + 1'b1;
            end
            if (dut.cpu_request_valid1 && dut.cpu_request_ready1) begin
                if (dut.private_cache1.cpu_line_hit)
                    reference_cache1_hits <= reference_cache1_hits + 1'b1;
                else
                    reference_cache1_misses <= reference_cache1_misses + 1'b1;
            end
            if (dut.system_memory_controller.memory_response_valid0 &&
                dut.system_memory_controller.state == 2'd2) begin
                if (dut.system_memory_controller.pending_write)
                    reference_memory_writes <= reference_memory_writes + 1'b1;
                else
                    reference_memory_reads <= reference_memory_reads + 1'b1;
            end

            if (dut.writeback_valid && dut.writeback_ready)
                dirty_bus_writebacks <= dirty_bus_writebacks + 1;

            if (dut.bus_snoop_valid && dut.bus_snoop_ready0 &&
                dut.bus_snoop_type == BUS_RD && dut.bus_snoop_requester_id &&
                dut.bus_snoop_hit0 && dut.bus_snoop_dirty0)
                core1_read_snooped_core0_m <= 1'b1;

            if (dut.bus_snoop_valid && dut.bus_snoop_ready1 &&
                dut.bus_snoop_type == BUS_RD && !dut.bus_snoop_requester_id &&
                dut.bus_snoop_hit1 && dut.bus_snoop_dirty1)
                core0_read_snooped_core1_m <= 1'b1;

            if (dut.bus_snoop_valid && dut.bus_snoop_ready0 &&
                dut.bus_snoop_type == BUS_UPGR && dut.bus_snoop_requester_id &&
                dut.bus_snoop_hit0 && dut.private_cache0.valid_array[0] &&
                dut.private_cache0.state_array[0] == MESI_S)
                core0_invalidated_by_upgrade <= 1'b1;
        end
    end

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        if ($test$plusargs("dump")) begin
            $dumpfile("waveforms/multicore_mesi_system.vcd");
            $dumpvars(0, tb_multicore_mesi_system);
        end
        tests_run = 0;
        tests_passed = 0;
        tests_failed = 0;
        cycles = 0;
        dirty_bus_writebacks = 0;
        core0_invalidated_by_upgrade = 1'b0;
        core1_read_snooped_core0_m = 1'b0;
        core0_read_snooped_core1_m = 1'b0;

        // Let the instruction_memory instances finish their own initial blocks,
        // then replace each instance's contents independently for this system
        // test. Encoding fields match instruction_decoder.v exactly.
        #1;
        for (instruction_index = 0; instruction_index < 256;
             instruction_index = instruction_index + 1) begin
            dut.instruction_memory0.memory[instruction_index] = 16'hF000;
            dut.instruction_memory1.memory[instruction_index] = 16'hF000;
        end

        // Core 0 stores 21 as Modified, waits while Core 1 reads and changes
        // the word, then reloads the latest value from Core 1.
        dut.instruction_memory0.memory[0] = encode_addi(3'd1, 3'd0, 6'd21);
        dut.instruction_memory0.memory[1] = encode_store(3'd1, 3'd0, 6'd0);
        for (i = 0; i < 20; i = i + 1)
            dut.instruction_memory0.memory[2 + i] =
                encode_addi(3'd5, 3'd5, 6'd1);
        dut.instruction_memory0.memory[22] = encode_load(3'd6, 3'd0, 6'd0);
        dut.instruction_memory0.memory[23] = 16'hF000;

        // Core 1 delays its first read until Core 0 owns a dirty copy. It then
        // reads 21, builds 42 from two legal signed immediates, writes it
        // through BusUpgr, and confirms its local value.
        for (i = 0; i < 8; i = i + 1)
            dut.instruction_memory1.memory[i] =
                encode_addi(3'd7, 3'd7, 6'd1);
        dut.instruction_memory1.memory[8] = encode_load(3'd2, 3'd0, 6'd0);
        dut.instruction_memory1.memory[9] = encode_addi(3'd3, 3'd0, 6'd21);
        dut.instruction_memory1.memory[10] = encode_addi(3'd3, 3'd3, 6'd21);
        dut.instruction_memory1.memory[11] = encode_store(3'd3, 3'd0, 6'd0);
        dut.instruction_memory1.memory[12] = encode_load(3'd4, 3'd0, 6'd0);
        dut.instruction_memory1.memory[13] = 16'hF000;

        repeat (2) @(posedge clk);
        #1;
        reset = 1'b0;

        while (!system_done && cycles < 1000) begin
            @(posedge clk);
            #1;
            cycles = cycles + 1;
        end

        check_bit("Both processor cores complete before timeout", system_done, 1'b1);
        check_bit("Core 0 reaches its halt instruction", core0_halted, 1'b1);
        check_bit("Core 1 reaches its halt instruction", core1_halted, 1'b1);
        check_word("Core 0 initialized the shared value", 
                   dut.core0.register_file_instance.registers[1], 16'd21);
        check_word("Core 0 completed its independent arithmetic work",
                   dut.core0.register_file_instance.registers[5], 16'd20);
        check_word("Core 1 read Core 0's Modified value",
                   dut.core1.register_file_instance.registers[2], 16'd21);
        check_word("Core 1 formed its replacement value",
                   dut.core1.register_file_instance.registers[3], 16'd42);
        check_word("Core 1 reads back its store", 
                   dut.core1.register_file_instance.registers[4], 16'd42);
        check_word("Core 0 later reads Core 1's latest value",
                   dut.core0.register_file_instance.registers[6], 16'd42);

        check_bit("Core 1 BusRd snooped Core 0 in Modified state",
                  core1_read_snooped_core0_m, 1'b1);
        check_bit("Core 1 BusUpgr invalidated Core 0's Shared copy",
                  core0_invalidated_by_upgrade, 1'b1);
        check_bit("Core 0 later BusRd snooped Core 1 in Modified state",
                  core0_read_snooped_core1_m, 1'b1);
        check_bit("Both cores used the shared coherence bus",
                  (bus_grant_count0 >= 2) && (bus_grant_count1 >= 2), 1'b1);
        check_bit("Both dirty BusRd transitions completed writebacks",
                  dirty_bus_writebacks >= 2, 1'b1);
        check_word("Backing memory contains the final coherent value",
                   dut.system_memory_controller.backing_memory.memory[0], 16'd42);
        check_word("Core 0 final cache line contains latest value",
                   dut.private_cache0.data_array[0], 16'd42);
        check_word("Core 1 final cache line contains latest value",
                   dut.private_cache1.data_array[0], 16'd42);
        check_bit("Core 0 final cache line is Shared",
                  dut.private_cache0.state_array[0] == MESI_S, 1'b1);
        check_bit("Core 1 final cache line is Shared",
                  dut.private_cache1.state_array[0] == MESI_S, 1'b1);
        check_word("Core 0 cache hit counter matches accepted requests",
                   core0_cache_hit_count[15:0], reference_cache0_hits[15:0]);
        check_word("Core 0 cache miss counter matches accepted requests",
                   core0_cache_miss_count[15:0], reference_cache0_misses[15:0]);
        check_word("Core 1 cache hit counter matches accepted requests",
                   core1_cache_hit_count[15:0], reference_cache1_hits[15:0]);
        check_word("Core 1 cache miss counter matches accepted requests",
                   core1_cache_miss_count[15:0], reference_cache1_misses[15:0]);
        check_word("Memory read counter matches completed reads",
                   memory_read_count[15:0], reference_memory_reads[15:0]);
        check_word("Memory write counter matches completed writes",
                   memory_write_count[15:0], reference_memory_writes[15:0]);
        check_word("Total memory count equals completed reads plus writes",
                   memory_transaction_count[15:0],
                   (reference_memory_reads + reference_memory_writes));
        check_word("Core 0 execution cycles match active-cycle reference",
                   core0_execution_cycle_count[15:0], reference_core0_cycles[15:0]);
        check_word("Core 1 execution cycles match active-cycle reference",
                   core1_execution_cycle_count[15:0], reference_core1_cycles[15:0]);
        check_word("System execution cycles match active-cycle reference",
                   system_execution_cycle_count[15:0], reference_system_cycles[15:0]);

        if (!system_done)
            $display("Timeout after %0d cycles: pc0=%h pc1=%h", cycles, core0_pc, core1_pc);
        $display("System completed in %0d cycles; bus grants: core0=%0d core1=%0d; dirty writebacks=%0d",
                 cycles, bus_grant_count0, bus_grant_count1, dirty_bus_writebacks);
        $display("\nMulticore MESI system test summary: %0d run, %0d passed, %0d failed.",
                 tests_run, tests_passed, tests_failed);
        if (tests_failed == 0)
            $display("OVERALL: PASS");
        else
            $display("OVERALL: FAIL");
        $finish;
    end

endmodule
