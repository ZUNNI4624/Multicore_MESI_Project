`timescale 1ns/1ps

// Compares the same two independent 19-instruction tasks run sequentially on
// one core and concurrently on two cores. Both systems use identical cache,
// memory-size, clock, and backing-memory latency parameters.
module tb_phase3_performance;

    reg clk;
    reg reset;

    wire [15:0] single_pc0;
    wire single_halted0;
    wire [15:0] single_pc1;
    wire single_halted1;
    wire single_done;
    wire [31:0] single_bus0;
    wire [31:0] single_bus1;
    wire [31:0] single_hit0;
    wire [31:0] single_miss0;
    wire [31:0] single_hit1;
    wire [31:0] single_miss1;
    wire [31:0] single_mem_reads;
    wire [31:0] single_mem_writes;
    wire [31:0] single_mem_transactions;
    wire [31:0] single_core0_cycles;
    wire [31:0] single_core1_cycles;
    wire [31:0] single_system_cycles;

    wire [15:0] dual_pc0;
    wire dual_halted0;
    wire [15:0] dual_pc1;
    wire dual_halted1;
    wire dual_done;
    wire [31:0] dual_bus0;
    wire [31:0] dual_bus1;
    wire [31:0] dual_hit0;
    wire [31:0] dual_miss0;
    wire [31:0] dual_hit1;
    wire [31:0] dual_miss1;
    wire [31:0] dual_mem_reads;
    wire [31:0] dual_mem_writes;
    wire [31:0] dual_mem_transactions;
    wire [31:0] dual_core0_cycles;
    wire [31:0] dual_core1_cycles;
    wire [31:0] dual_system_cycles;

    integer tests_run;
    integer tests_passed;
    integer tests_failed;
    integer i;
    integer cycles_waited;
    real measured_speedup;

    multicore_mesi_system #(
        .CACHE_LINES(4), .MEM_WORDS(64), .MEMORY_RESPONSE_LATENCY(3)
    ) single_system (
        .clk(clk), .reset(reset),
        .core0_program_counter(single_pc0), .core0_halted(single_halted0),
        .core1_program_counter(single_pc1), .core1_halted(single_halted1),
        .system_done(single_done),
        .bus_grant_count0(single_bus0), .bus_grant_count1(single_bus1),
        .core0_cache_hit_count(single_hit0), .core0_cache_miss_count(single_miss0),
        .core1_cache_hit_count(single_hit1), .core1_cache_miss_count(single_miss1),
        .memory_read_count(single_mem_reads), .memory_write_count(single_mem_writes),
        .memory_transaction_count(single_mem_transactions),
        .core0_execution_cycle_count(single_core0_cycles),
        .core1_execution_cycle_count(single_core1_cycles),
        .system_execution_cycle_count(single_system_cycles)
    );

    multicore_mesi_system #(
        .CACHE_LINES(4), .MEM_WORDS(64), .MEMORY_RESPONSE_LATENCY(3)
    ) dual_system (
        .clk(clk), .reset(reset),
        .core0_program_counter(dual_pc0), .core0_halted(dual_halted0),
        .core1_program_counter(dual_pc1), .core1_halted(dual_halted1),
        .system_done(dual_done),
        .bus_grant_count0(dual_bus0), .bus_grant_count1(dual_bus1),
        .core0_cache_hit_count(dual_hit0), .core0_cache_miss_count(dual_miss0),
        .core1_cache_hit_count(dual_hit1), .core1_cache_miss_count(dual_miss1),
        .memory_read_count(dual_mem_reads), .memory_write_count(dual_mem_writes),
        .memory_transaction_count(dual_mem_transactions),
        .core0_execution_cycle_count(dual_core0_cycles),
        .core1_execution_cycle_count(dual_core1_cycles),
        .system_execution_cycle_count(dual_system_cycles)
    );

    always #5 clk = ~clk;

    function [15:0] encode_addi;
        input [2:0] destination;
        input [2:0] source;
        input [5:0] immediate;
        begin encode_addi = {4'h6, destination, source, immediate}; end
    endfunction

    function [15:0] encode_load;
        input [2:0] destination;
        input [2:0] base;
        input [5:0] offset;
        begin encode_load = {4'h7, destination, base, offset}; end
    endfunction

    function [15:0] encode_store;
        input [2:0] source;
        input [2:0] base;
        input [5:0] offset;
        begin encode_store = {4'h8, source, base, offset}; end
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
                $display("FAIL: %0s (expected=%b got=%b)", name,
                         expected_value, actual_value);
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
                $display("FAIL: %0s (expected=%h got=%h)", name,
                         expected_value, actual_value);
            end
        end
    endtask

    // Task A: 16 increments, store at byte address 0, then load it.
    task build_task_a;
        input integer which_system;
        integer k;
        begin
            if (which_system == 0) begin
                for (k = 0; k < 16; k = k + 1)
                    single_system.instruction_memory0.memory[k] =
                        encode_addi(3'd1, 3'd1, 6'd1);
                single_system.instruction_memory0.memory[16] =
                    encode_store(3'd1, 3'd0, 6'd0);
                single_system.instruction_memory0.memory[17] =
                    encode_load(3'd3, 3'd0, 6'd0);
                // Address 8 maps to the same direct-mapped line as address 0.
                single_system.instruction_memory0.memory[18] =
                    encode_store(3'd1, 3'd0, 6'd8);
            end else begin
                for (k = 0; k < 16; k = k + 1)
                    dual_system.instruction_memory0.memory[k] =
                        encode_addi(3'd1, 3'd1, 6'd1);
                dual_system.instruction_memory0.memory[16] =
                    encode_store(3'd1, 3'd0, 6'd0);
                dual_system.instruction_memory0.memory[17] =
                    encode_load(3'd3, 3'd0, 6'd0);
                dual_system.instruction_memory0.memory[18] =
                    encode_store(3'd1, 3'd0, 6'd8);
            end
        end
    endtask

    // Task B: 16 increments, store at byte address 2, then load it.
    task build_task_b;
        input integer which_system;
        integer k;
        begin
            if (which_system == 0) begin
                for (k = 0; k < 16; k = k + 1)
                    single_system.instruction_memory0.memory[19 + k] =
                        encode_addi(3'd2, 3'd2, 6'd1);
                single_system.instruction_memory0.memory[35] =
                    encode_store(3'd2, 3'd0, 6'd2);
                single_system.instruction_memory0.memory[36] =
                    encode_load(3'd4, 3'd0, 6'd2);
                // Address 10 maps to the same line as task B's address 2.
                single_system.instruction_memory0.memory[37] =
                    encode_store(3'd2, 3'd0, 6'd10);
                single_system.instruction_memory0.memory[38] = 16'hF000;
            end else begin
                for (k = 0; k < 16; k = k + 1)
                    dual_system.instruction_memory1.memory[k] =
                        encode_addi(3'd2, 3'd2, 6'd1);
                dual_system.instruction_memory1.memory[16] =
                    encode_store(3'd2, 3'd0, 6'd2);
                dual_system.instruction_memory1.memory[17] =
                    encode_load(3'd4, 3'd0, 6'd2);
                dual_system.instruction_memory1.memory[18] =
                    encode_store(3'd2, 3'd0, 6'd10);
                dual_system.instruction_memory1.memory[19] = 16'hF000;
            end
        end
    endtask

    initial begin
        clk = 1'b0;
        reset = 1'b1;
        tests_run = 0;
        tests_passed = 0;
        tests_failed = 0;
        cycles_waited = 0;
        measured_speedup = 0.0;

        if ($test$plusargs("dump")) begin
            $dumpfile("waveforms/phase3_performance.vcd");
            $dumpvars(0, tb_phase3_performance);
        end

        #1;
        for (i = 0; i < 256; i = i + 1) begin
            single_system.instruction_memory0.memory[i] = 16'hF000;
            single_system.instruction_memory1.memory[i] = 16'hF000;
            dual_system.instruction_memory0.memory[i] = 16'hF000;
            dual_system.instruction_memory1.memory[i] = 16'hF000;
        end

        // Single-core baseline executes both tasks sequentially on Core 0.
        build_task_a(0);
        build_task_b(0);
        // Dual-core case executes the same task A and task B concurrently.
        build_task_a(1);
        build_task_b(1);

        repeat (2) @(posedge clk);
        #1;
        reset = 1'b0;

        while ((!single_done || !dual_done) && cycles_waited < 5000) begin
            @(posedge clk);
            #1;
            cycles_waited = cycles_waited + 1;
        end

        check_bit("Single-core baseline completes before timeout", single_done, 1'b1);
        check_bit("Dual-core workload completes before timeout", dual_done, 1'b1);
        check_word("Single baseline task A result", 
                   single_system.core0.register_file_instance.registers[1], 16'd16);
        check_word("Single baseline task A loadback",
                   single_system.core0.register_file_instance.registers[3], 16'd16);
        check_word("Single baseline task B result",
                   single_system.core0.register_file_instance.registers[2], 16'd16);
        check_word("Single baseline task B loadback",
                   single_system.core0.register_file_instance.registers[4], 16'd16);
        check_word("Dual Core 0 task A result",
                   dual_system.core0.register_file_instance.registers[1], 16'd16);
        check_word("Dual Core 0 task A loadback",
                   dual_system.core0.register_file_instance.registers[3], 16'd16);
        check_word("Dual Core 1 task B result",
                   dual_system.core1.register_file_instance.registers[2], 16'd16);
        check_word("Dual Core 1 task B loadback",
                   dual_system.core1.register_file_instance.registers[4], 16'd16);
        check_word("Single memory word 0 contains task A result",
                   single_system.system_memory_controller.backing_memory.memory[0], 16'd16);
        check_word("Single memory word 1 contains task B result",
                   single_system.system_memory_controller.backing_memory.memory[1], 16'd16);
        check_word("Dual memory word 0 contains task A result",
                   dual_system.system_memory_controller.backing_memory.memory[0], 16'd16);
        check_word("Dual memory word 1 contains task B result",
                   dual_system.system_memory_controller.backing_memory.memory[1], 16'd16);

        check_bit("Equivalent workloads have equal total CPU data accesses",
                  (single_hit0 + single_miss0 + single_hit1 + single_miss1) ==
                  (dual_hit0 + dual_miss0 + dual_hit1 + dual_miss1), 1'b1);
        check_bit("Equivalent workloads have equal memory transaction counts",
                  single_mem_transactions == dual_mem_transactions, 1'b1);
        check_bit("Cycle counters are nonzero for both configurations",
                  (single_core0_cycles != 0) && (dual_system_cycles != 0), 1'b1);

        if (dual_system_cycles != 0)
            measured_speedup = (single_core0_cycles * 1.0) / dual_system_cycles;
        $display("Single-core cycles=%0d; dual-core cycles=%0d; measured speedup=%0.3f",
                 single_core0_cycles, dual_system_cycles, measured_speedup);
        $display("Single cache H/M: C0=%0d/%0d C1=%0d/%0d; memory R/W/T=%0d/%0d/%0d",
                 single_hit0, single_miss0, single_hit1, single_miss1,
                 single_mem_reads, single_mem_writes, single_mem_transactions);
        $display("Dual cache H/M: C0=%0d/%0d C1=%0d/%0d; memory R/W/T=%0d/%0d/%0d",
                 dual_hit0, dual_miss0, dual_hit1, dual_miss1,
                 dual_mem_reads, dual_mem_writes, dual_mem_transactions);

        $display("\nPhase 3 performance test summary: %0d run, %0d passed, %0d failed.",
                 tests_run, tests_passed, tests_failed);
        if (tests_failed == 0)
            $display("OVERALL: PASS");
        else
            $display("OVERALL: FAIL");
        $finish;
    end

endmodule
