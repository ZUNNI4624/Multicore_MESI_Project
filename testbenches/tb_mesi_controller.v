`timescale 1ns/1ps

module tb_mesi_controller;

    reg [1:0] current_state;
    reg [3:0] event_code;
    reg bus_shared;
    reg bus_data_valid;
    wire [1:0] next_state;
    wire bus_request;
    wire [1:0] bus_request_type;
    wire memory_read_required;
    wire writeback_required;
    wire invalidate_line;
    wire downgrade_line;
    wire supply_dirty_data;

    integer tests_run;
    integer tests_passed;
    integer tests_failed;

    mesi_controller dut (
        .current_state(current_state),
        .event_code(event_code),
        .bus_shared(bus_shared),
        .bus_data_valid(bus_data_valid),
        .next_state(next_state),
        .bus_request(bus_request),
        .bus_request_type(bus_request_type),
        .memory_read_required(memory_read_required),
        .writeback_required(writeback_required),
        .invalidate_line(invalidate_line),
        .downgrade_line(downgrade_line),
        .supply_dirty_data(supply_dirty_data)
    );

    task check_transition;
        input [8*64-1:0] test_name;
        input [1:0] expected_state;
        input expected_bus_request;
        input [1:0] expected_bus_type;
        input expected_memory_read;
        input expected_writeback;
        input expected_invalidate;
        input expected_downgrade;
        input expected_supply;
        reg [7:0] actual_actions;
        reg [7:0] expected_actions;
        begin
            #1;
            actual_actions = {bus_request, bus_request_type,
                              memory_read_required, writeback_required,
                              invalidate_line, downgrade_line, supply_dirty_data};
            expected_actions = {expected_bus_request, expected_bus_type,
                                expected_memory_read, expected_writeback,
                                expected_invalidate, expected_downgrade,
                                expected_supply};
            tests_run = tests_run + 1;
            if ((next_state === expected_state) &&
                (actual_actions === expected_actions)) begin
                tests_passed = tests_passed + 1;
                $display("PASS: %0s", test_name);
            end else begin
                tests_failed = tests_failed + 1;
                $display("FAIL: %0s (state %b expected %b, actions %b expected %b)",
                         test_name, next_state, expected_state,
                         actual_actions, expected_actions);
            end
        end
    endtask

    initial begin
        tests_run = 0;
        tests_passed = 0;
        tests_failed = 0;
        current_state = 2'b00;
        event_code = 4'd0;
        bus_shared = 1'b0;
        bus_data_valid = 1'b0;

        // Stable read hits and local write-hit transitions.
        current_state = 2'b11; event_code = 4'd1;
        check_transition("Read hit in M", 2'b11, 0, 2'b00, 0, 0, 0, 0, 0);
        current_state = 2'b10;
        check_transition("Read hit in E", 2'b10, 0, 2'b00, 0, 0, 0, 0, 0);
        current_state = 2'b01;
        check_transition("Read hit in S", 2'b01, 0, 2'b00, 0, 0, 0, 0, 0);

        current_state = 2'b11; event_code = 4'd2;
        check_transition("Write hit in M", 2'b11, 0, 2'b00, 0, 0, 0, 0, 0);
        current_state = 2'b10;
        check_transition("Write hit in E upgrades locally", 2'b11, 0, 2'b00, 0, 0, 0, 0, 0);
        current_state = 2'b01;
        check_transition("Write hit in S requests BusUpgr", 2'b01, 1, 2'b10, 0, 0, 0, 0, 0);

        // Misses request BusRd or BusRdX; completion chooses E/S or M.
        current_state = 2'b00; event_code = 4'd3;
        check_transition("Read miss requests BusRd", 2'b00, 1, 2'b00, 0, 0, 0, 0, 0);
        event_code = 4'd4;
        check_transition("Write miss requests BusRdX", 2'b00, 1, 2'b01, 0, 0, 0, 0, 0);
        event_code = 4'd5; bus_shared = 1'b0; bus_data_valid = 1'b0;
        check_transition("Unshared BusRd completes in E and needs memory", 2'b10,
                         0, 2'b00, 1, 0, 0, 0, 0);
        bus_shared = 1'b1; bus_data_valid = 1'b1;
        check_transition("Shared dirty BusRd completes in S with bus data", 2'b01,
                         0, 2'b00, 0, 0, 0, 0, 0);
        event_code = 4'd6; bus_shared = 1'b0; bus_data_valid = 1'b1;
        check_transition("BusRdX completes in M", 2'b11, 0, 2'b00, 0, 0, 0, 0, 0);
        event_code = 4'd7;
        check_transition("BusUpgr completes in M", 2'b11, 0, 2'b00, 0, 0, 0, 0, 0);

        // Snoop responses and eviction actions.
        event_code = 4'd8; current_state = 2'b11;
        check_transition("Snoop BusRd downgrades M and supplies dirty data", 2'b01,
                         0, 2'b00, 0, 1, 0, 1, 1);
        current_state = 2'b10;
        check_transition("Snoop BusRd downgrades E", 2'b01,
                         0, 2'b00, 0, 0, 0, 1, 0);
        event_code = 4'd9; current_state = 2'b11;
        check_transition("Snoop BusRdX invalidates M and supplies data", 2'b00,
                         0, 2'b00, 0, 0, 1, 0, 1);
        current_state = 2'b01;
        check_transition("Snoop BusRdX invalidates S", 2'b00,
                         0, 2'b00, 0, 0, 1, 0, 0);
        event_code = 4'd10;
        check_transition("Snoop BusUpgr invalidates S", 2'b00,
                         0, 2'b00, 0, 0, 1, 0, 0);
        event_code = 4'd11; current_state = 2'b11;
        check_transition("Modified eviction requires writeback", 2'b00,
                         0, 2'b00, 0, 1, 1, 0, 0);

        $display("\nMESI controller test summary: %0d run, %0d passed, %0d failed.",
                 tests_run, tests_passed, tests_failed);
        if (tests_failed == 0)
            $display("OVERALL: PASS");
        else
            $display("OVERALL: FAIL");
        $finish;
    end

endmodule
