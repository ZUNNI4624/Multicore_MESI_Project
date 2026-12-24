`timescale 1ns/1ps
// A separate simulation root. Samples the existing RTL without changing it.
`ifdef DASH_COHERENCE
  `define T tb_mesi_coherence
  `define C0 tb_mesi_coherence.cache0
  `define C1 tb_mesi_coherence.cache1
  `define CLK tb_mesi_coherence.clk
  `define RESET tb_mesi_coherence.reset
  `define LINES 2
  `define SV tb_mesi_coherence.snoop_valid
  `define ST tb_mesi_coherence.snoop_type
  `define SA tb_mesi_coherence.snoop_address
  `define SR tb_mesi_coherence.snoop_requester_id
  `define SH0 tb_mesi_coherence.snoop_hit0
  `define SH1 tb_mesi_coherence.snoop_hit1
  `define MV0 tb_mesi_coherence.mem_req_valid0
  `define MR0 tb_mesi_coherence.mem_req_ready0
  `define MW0 tb_mesi_coherence.mem_req_write0
  `define MA0 tb_mesi_coherence.mem_address0
  `define MD0 tb_mesi_coherence.mem_wdata0
  `define MV1 tb_mesi_coherence.mem_req_valid1
  `define MR1 tb_mesi_coherence.mem_req_ready1
  `define MW1 tb_mesi_coherence.mem_req_write1
  `define MA1 tb_mesi_coherence.mem_address1
  `define MD1 tb_mesi_coherence.mem_wdata1
`else
  `ifdef DASH_DIRTY
    `define D tb_dirty_busrdx_e2e.dut
  `elsif DASH_BENCH
    `define D tb_phase3_performance.dual_system
  `else
    `define D tb_multicore_mesi_system.dut
  `endif
  `define C0 `D.private_cache0
  `define C1 `D.private_cache1
  `define CLK `D.clk
  `define RESET `D.reset
  `define LINES 4
  `define SV `D.bus_snoop_valid
  `define ST `D.bus_snoop_type
  `define SA `D.bus_snoop_address
  `define SR `D.bus_snoop_requester_id
  `define SH0 `D.bus_snoop_hit0
  `define SH1 `D.bus_snoop_hit1
  `define MV0 `D.cache_memory_request_valid0
  `define MR0 `D.cache_memory_request_ready0
  `define MW0 `D.cache_memory_request_write0
  `define MA0 `D.cache_memory_address0
  `define MD0 `D.cache_memory_write_data0
  `define MV1 `D.cache_memory_request_valid1
  `define MR1 `D.cache_memory_request_ready1
  `define MW1 `D.cache_memory_request_write1
  `define MA1 `D.cache_memory_address1
  `define MD1 `D.cache_memory_write_data1
`endif

module dashboard_monitor;
    integer sample, i;
    reg [31:0] last_focus0, last_focus1;
    initial begin
        if ($test$plusargs("dashdump")) begin
`ifdef DASH_COHERENCE
            $dumpfile("waveforms/mesi_coherence_trace.vcd");
            $dumpvars(0, tb_mesi_coherence);
`elsif DASH_BENCH
            $dumpfile("waveforms/performance_dual_trace.vcd");
            $dumpvars(0, tb_phase3_performance.dual_system);
`endif
        end
    end
    wire [31:0] focus0 = (`SV && `SH0) ? `C0.snoop_index :
        (`C0.cpu_request_valid && `C0.cpu_request_ready) ? `C0.cpu_index : last_focus0;
    wire [31:0] focus1 = (`SV && `SH1) ? `C1.snoop_index :
        (`C1.cpu_request_valid && `C1.cpu_request_ready) ? `C1.cpu_index : last_focus1;
    always @(posedge `CLK) begin
        if (`RESET) begin
            sample <= 0;
            last_focus0 <= 0;
            last_focus1 <= 0;
        end
        else begin
            last_focus0 <= focus0;
            last_focus1 <= focus1;
            // Sample pre-update values at each rising edge. $time is in ns.
`ifdef DASH_COHERENCE
            $display("DASH|F|%0d|%0d|----|----|%0d|%0d|%0d|%0d", sample, $time,
                (`T.cpu_valid0 ? 7 : 8), (`T.cpu_valid1 ? 7 : 8), focus0, focus1);
`else
            $display("DASH|F|%0d|%0d|%h|%h|%0d|%0d|%0d|%0d", sample, $time,
                `D.core0_program_counter, `D.core1_program_counter,
                `D.core0.state, `D.core1.state, focus0, focus1);
`endif
            for (i = 0; i < `LINES; i = i + 1) begin
                $display("DASH|C|%0d|0|%0d|%b|%b|%h|%h", sample, i,
                    `C0.state_array[i], `C0.valid_array[i],
                    (`C0.tag_array[i] * (`LINES * 2) + i * 2), `C0.data_array[i]);
                $display("DASH|C|%0d|1|%0d|%b|%b|%h|%h", sample, i,
                    `C1.state_array[i], `C1.valid_array[i],
                    (`C1.tag_array[i] * (`LINES * 2) + i * 2), `C1.data_array[i]);
            end
            if (`SV)
                $display("DASH|B|%0d|%b|%b|%h|%b|%b", sample, `SR, `ST, `SA, `SH0, `SH1);
            if (`C0.cpu_request_valid && `C0.cpu_request_ready)
                $display("DASH|A|%0d|0|%b|%h|%h|%b", sample, `C0.cpu_request_write,
                    `C0.cpu_address, `C0.cpu_write_data, `C0.cpu_line_hit);
            if (`C1.cpu_request_valid && `C1.cpu_request_ready)
                $display("DASH|A|%0d|1|%b|%h|%h|%b", sample, `C1.cpu_request_write,
                    `C1.cpu_address, `C1.cpu_write_data, `C1.cpu_line_hit);
            if (`MV0 && `MR0)
                $display("DASH|M|%0d|0|%b|%h|%h", sample, `MW0, `MA0, `MD0);
            if (`MV1 && `MR1)
                $display("DASH|M|%0d|1|%b|%h|%h", sample, `MW1, `MA1, `MD1);
`ifdef DASH_COHERENCE
            if (`T.bus_mem_req_valid && `T.bus_mem_req_ready)
                $display("DASH|W|%0d|%h|%h", sample, `T.bus_mem_address, `T.bus_mem_wdata);
`else
            if (`D.writeback_valid && `D.writeback_ready)
                $display("DASH|W|%0d|%h|%h", sample, `D.writeback_address, `D.writeback_data);
`endif
            sample <= sample + 1;
        end
    end
endmodule
