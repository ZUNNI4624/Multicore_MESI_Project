`timescale 1ns/1ps

// Exercises dirty data forwarding during BusRdX through the production
// integrated cache, bus, memory-controller, and shared-memory instances.
module tb_dirty_busrdx_e2e;
    reg clk;
    reg reset;
    wire [15:0] pc0, pc1;
    wire halted0, halted1, done;
    wire [31:0] hits0, misses0, hits1, misses1;
    wire [31:0] mem_reads, mem_writes, mem_total;
    wire [31:0] core0_cycles, core1_cycles, system_cycles;
    integer tests_run, tests_passed, tests_failed, cycle;
    integer dirty_rdx_seen, forwarded_value_seen, backing_write_seen;

    multicore_mesi_system #(
        .CACHE_LINES(4), .MEM_WORDS(64), .MEMORY_RESPONSE_LATENCY(4)
    ) dut (
        .clk(clk), .reset(reset),
        .core0_program_counter(pc0), .core0_halted(halted0),
        .core1_program_counter(pc1), .core1_halted(halted1),
        .system_done(done), .bus_grant_count0(), .bus_grant_count1(),
        .core0_cache_hit_count(hits0), .core0_cache_miss_count(misses0),
        .core1_cache_hit_count(hits1), .core1_cache_miss_count(misses1),
        .memory_read_count(mem_reads), .memory_write_count(mem_writes),
        .memory_transaction_count(mem_total),
        .core0_execution_cycle_count(core0_cycles),
        .core1_execution_cycle_count(core1_cycles),
        .system_execution_cycle_count(system_cycles)
    );

    always #5 clk = ~clk;

    function [15:0] encode_addi;
        input [2:0] destination;
        input [2:0] source;
        input [5:0] immediate;
        begin encode_addi = {4'h6, destination, source, immediate}; end
    endfunction

    function [15:0] encode_store;
        input [2:0] source;
        input [2:0] base;
        input [5:0] offset;
        begin encode_store = {4'h8, source, base, offset}; end
    endfunction

    function [15:0] encode_load;
        input [2:0] destination;
        input [2:0] base;
        input [5:0] offset;
        begin encode_load = {4'h7, destination, base, offset}; end
    endfunction

    task check;
        input [8*76-1:0] label_text;
        input condition;
        begin
            tests_run = tests_run + 1;
            if (condition === 1'b1) begin
                tests_passed = tests_passed + 1;
                $display("PASS: %0s", label_text);
            end else begin
                tests_failed = tests_failed + 1;
                $display("FAIL: %0s", label_text);
            end
        end
    endtask

    // Observe the production snoop/response interface for a dirty BusRdX
    // from Core 1 and the subsequent backing-memory write of the forwarded
    // old value when Core 0 later performs BusRd.
    always @(posedge clk) begin
        if (reset) begin
            dirty_rdx_seen <= 0;
            forwarded_value_seen <= 0;
            backing_write_seen <= 0;
        end else begin
            if (dut.coherence_bus.snoop_valid &&
                dut.coherence_bus.snoop_type == 2'b01 &&
                dut.coherence_bus.snoop_requester_id == 1'b1 &&
                dut.bus_snoop_dirty0 && dut.bus_snoop_data0 == 16'd21)
                dirty_rdx_seen <= 1;

            if (dut.coherence_bus.response_valid1 &&
                dut.coherence_bus.response_data_valid1 &&
                dut.coherence_bus.response_data1 == 16'd21)
                forwarded_value_seen <= 1;

            if (dut.system_memory_controller.writeback_valid &&
                dut.system_memory_controller.writeback_ready &&
                dut.system_memory_controller.writeback_address == 16'd0 &&
                dut.system_memory_controller.writeback_data == 16'd30)
                backing_write_seen <= 1;
        end
    end

    initial begin
        clk = 0;
        reset = 1;
        if ($test$plusargs("dump")) begin
            $dumpfile("waveforms/dirty_busrdx_e2e.vcd");
            $dumpvars(0, tb_dirty_busrdx_e2e);
        end
        tests_run = 0;
        tests_passed = 0;
        tests_failed = 0;
        cycle = 0;
        dirty_rdx_seen = 0;
        forwarded_value_seen = 0;
        backing_write_seen = 0;

        #1;
        for (cycle = 0; cycle < 256; cycle = cycle + 1) begin
            dut.instruction_memory0.memory[cycle] = 16'hF000;
            dut.instruction_memory1.memory[cycle] = 16'hF000;
        end

        // Core 0 first puts 21 into its cache in M, waits, then reads the
        // block after Core 1 has replaced it with 42.
        dut.instruction_memory0.memory[0] = encode_addi(3'd1, 3'd0, 6'd21);
        dut.instruction_memory0.memory[1] = encode_store(3'd1, 3'd0, 6'd0);
        for (cycle = 0; cycle < 20; cycle = cycle + 1)
            dut.instruction_memory0.memory[2 + cycle] =
                encode_addi(3'd5, 3'd5, 6'd1);
        dut.instruction_memory0.memory[22] = encode_load(3'd6, 3'd0, 6'd0);
        dut.instruction_memory0.memory[23] = 16'hF000;

        // The immediate BusRdX forces a dirty-owner intervention and receives
        // 21 before applying its own full-word store of 30 (within the
        // signed six-bit immediate's positive range).
        dut.instruction_memory1.memory[0] = encode_addi(3'd3, 3'd0, 6'd30);
        dut.instruction_memory1.memory[1] = encode_store(3'd3, 3'd0, 6'd0);
        dut.instruction_memory1.memory[2] = encode_load(3'd4, 3'd0, 6'd0);
        dut.instruction_memory1.memory[3] = 16'hF000;

        repeat (2) @(posedge clk);
        #1 reset = 0;

        cycle = 0;
        while (!done && cycle < 2000) begin
            @(posedge clk);
            #1 cycle = cycle + 1;
        end

        check("Both cores complete before timeout", done);
        check("Core 1 BusRdX snoops Core 0 Modified data", dirty_rdx_seen);
        check("BusRdX forwards the prior dirty value to Core 1", forwarded_value_seen);
        check("Core 1 observes its replacement value", 
              dut.core1.register_file_instance.registers[4] == 16'd30);
        check("Core 0 later observes Core 1's updated value",
              dut.core0.register_file_instance.registers[6] == 16'd30);
        check("Dirty replacement value is written to backing memory",
              backing_write_seen &&
              dut.system_memory_controller.backing_memory.memory[0] == 16'd30);
        check("Core 0 cache line ends Shared", 
              dut.private_cache0.state_array[0] == 2'b01);
        check("Core 1 cache line ends Shared",
              dut.private_cache1.state_array[0] == 2'b01);

        $display("TRACE: r3=%h r4=%h r6=%h mem[0]=%h c0data=%h c1data=%h memR/W/T=%0d/%0d/%0d",
                 dut.core1.register_file_instance.registers[3],
                 dut.core1.register_file_instance.registers[4],
                 dut.core0.register_file_instance.registers[6],
                 dut.system_memory_controller.backing_memory.memory[0],
                 dut.private_cache0.data_array[0], dut.private_cache1.data_array[0],
                 mem_reads, mem_writes, mem_total);

        $display("\nDirty BusRdX end-to-end summary: %0d run, %0d passed, %0d failed.",
                 tests_run, tests_passed, tests_failed);
        if (tests_failed == 0) $display("OVERALL: PASS");
        else $display("OVERALL: FAIL");
        $finish;
    end
endmodule
