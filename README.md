# Multicore Processor with MESI Cache Coherence

## 1. Project overview

**Project title:** Design and Implementation of a Multicore Processor with MESI Cache Coherence

The project builds a small 16-bit RISC processor system with two cores. A multicore processor places multiple independent processing cores in one system so they can run separate instruction streams and share memory. Each core has its own registers and instruction path, and it can issue loads and stores through a private cache.

Private caches make data access faster, but they can each hold a copy of the same memory word. If one core changes its copy, another core must not keep using an old value. MESI coherence tracks each cached word as **Modified**, **Exclusive**, **Shared**, or **Invalid**, and coordinates ownership changes between caches.

The intended complete system has two independent processor cores, one private cache per core, a shared coherence bus/system, and shared main memory. Phase 1 and Phase 2 modules are implemented and individually verified. The production shared bus, its arbitration and dirty-snoop-writeback integration are Phase 3 work; the two caches are not yet connected as a complete system through a production bus.

## 2. Project architecture

Each processor has its own instruction memory and data interface. Its data interface is designed to connect to its own private cache. The caches use coherence transactions to maintain a consistent view of shared data. The shared main memory provides two lower-level request/response ports and arbitrates between them.

```mermaid
flowchart LR
    C0[Core 0] -->|load/store request and response| P0[Private Cache 0]
    C1[Core 1] -->|load/store request and response| P1[Private Cache 1]
    P0 <-->|BusRd / BusRdX / BusUpgr and snoops| BUS[Shared Bus / Coherence System<br/>Phase 3 pending]
    P1 <-->|BusRd / BusRdX / BusUpgr and snoops| BUS
    P0 -.->|backing-memory port 0| MEM[Shared Main Memory]
    P1 -.->|backing-memory port 1| MEM
    BUS -.->|dirty snoop writebacks must be arbitrated| MEM
```

**Implemented:** Phase 1 processor and memory modules; Phase 2 `private_cache` and `mesi_controller`; a test-only two-cache coherence bus exists inside `tb_mesi_coherence.v`.

**Pending:** the reusable Phase 3 shared bus/coherence system, system integration that connects both processor cores through their caches, and arbitration that combines cache fills/evictions with dirty data written back after a snoop.

## 3. Completed work — Phase 1

| Module | Responsibility |
|---|---|
| `alu` | Combinational 16-bit arithmetic and logic operations. |
| `register_file` | Eight 16-bit general-purpose registers, two asynchronous reads and one synchronous write; R0 stays zero. |
| `control_unit` | Combinational opcode decoding into execution and memory control signals. |
| `instruction_decoder` | Extracts opcode, register, immediate and jump-target fields from a 16-bit instruction. |
| `instruction_fetch` | Maintains a 16-bit byte-addressed PC; advances by two bytes and supports branch, jump and enable/stall. |
| `instruction_memory` | Configurable, combinational-read instruction storage, addressed in bytes. |
| `load_store_unit` | Calculates effective addresses and holds load/store requests while waiting for memory/cache completion. |
| `processor_core` | Multi-cycle FSM integrating fetch, decode, execution, register writeback and cache-facing data transactions. |
| `dual_core_system` | Instantiates two independent processor cores and exposes separate instruction and data interfaces plus status. |
| `shared_main_memory` | Shared 16-bit memory with two request/response ports, round-robin arbitration and configurable response latency. |

The core supports ADD, SUB, AND, OR, XOR, NOT, ADDI, LD, ST, BEQ and JMP. Instruction memory is separate per core. `dual_core_system` exposes independent data interfaces but does not instantiate caches or a shared coherence bus.

## 4. Completed work — Phase 2

`private_cache` implements a configurable, direct-mapped cache. Each line stores a tag, 16-bit data word, valid bit and 2-bit MESI state. It detects hits and misses, serves hit data, allocates lines, replaces lines and writes back dirty victims before reusing them. `mesi_controller` provides the MESI state transition and action decode used by the cache.

The implemented states are **M** (Modified), **E** (Exclusive), **S** (Shared) and **I** (Invalid). Cache misses request BusRd for reads and BusRdX for writes. A write to an S line requests BusUpgr. Snoops can downgrade a line or invalidate it; an M owner exposes its latest data so the bus can forward it or write it back. A read miss becomes E when no peer has a copy, or S when a peer does.

This coordination prevents a cache from retaining a usable stale copy after another core obtains write ownership. The cache module has bus request/response and snoop ports, but Phase 3 must implement the production bus that serializes requests, broadcasts snoops, gathers responses and returns a result to the correct requester. For a BusRd snooping an M line, that bus must write the dirty data to memory before completing the transaction. For BusRdX, it must forward that data to the new owner.

The current cache organization is one 16-bit word per line, full-word loads/stores, one outstanding CPU request per cache and one outstanding backing-memory request per cache. `CACHE_LINES` must be a power of two from 2 through 16384. Addresses are 16-bit byte addresses; `address[15:1]` is the word address and bit 0 is ignored.

## 5. Project folder structure

```text
Multicore_MESI_Project/
├── README.md
├── tb_alu.vvp                 # Existing compiled simulation artifact
├── tb_register_file.vvp       # Existing compiled simulation artifact
├── cache/
│   ├── mesi_controller.v
│   └── private_cache.v
├── docs/
│   ├── phase1_integration_interfaces.md
│   └── phase2_integration_interfaces.md
├── memory/
│   ├── instruction_memory.v
│   └── shared_main_memory.v
├── processor/
│   ├── alu.v
│   ├── control_unit.v
│   ├── dual_core_system.v
│   ├── instruction_decoder.v
│   ├── instruction_fetch.v
│   ├── load_store_unit.v
│   ├── processor_core.v
│   └── register_file.v
└── testbenches/
    ├── tb_alu.v
    ├── tb_control_unit.v
    ├── tb_dual_core_system.v
    ├── tb_instruction_decoder.v
    ├── tb_instruction_fetch.v
    ├── tb_instruction_memory.v
    ├── tb_load_store_unit.v
    ├── tb_mesi_coherence.v
    ├── tb_mesi_controller.v
    ├── tb_private_cache.v
    ├── tb_processor_core.v
    ├── tb_register_file.v
    └── tb_shared_main_memory.v
```

The two `.vvp` files shown at the root were present during inspection; they are
compiled simulation artifacts, not source modules. New runs can place their
output under `/tmp` as shown below.

## 6. Verification results

The recorded Phase 1 regression result is **124 passed, 0 failed**. The combined Phase 1 and Phase 2 regression result is **207 passed, 0 failed** across 13 testbenches. A combined Icarus Verilog compilation of the processor, cache and memory source files succeeded.

Icarus Verilog reports benign `@*` sensitivity warnings for the `state_array` in `cache/private_cache.v`. These warnings appeared during cache tests and the combined source compile; the recorded tests still passed.

## 7. Software and tools

- **HDL:** Verilog-2001 (`iverilog -g2001`)
- **Simulator/compiler:** Icarus Verilog
- **Environment:** MSYS2 UCRT64
- **Waveform viewer:** GTKWave is installed in the stated development environment. Current testbenches report results in the terminal and do not create waveform dump files by default.

Open the project in an MSYS2 UCRT64 terminal:

```sh
cd /c/Users/gs277/Multicore_MESI_Project
```

If needed, select the UCRT64 tools in a regular MSYS2 shell:

```sh
export MSYSTEM=UCRT64
export PATH=/ucrt64/bin:/usr/bin
```

Compile and run one existing testbench (example: ALU):

```sh
iverilog -g2001 -Wall -s tb_alu -o /tmp/tb_alu.vvp \
  processor/*.v cache/*.v memory/*.v testbenches/tb_alu.v
vvp /tmp/tb_alu.vvp
```

Change `tb_alu` and the testbench path to run another test. For example, the coherence test is `tb_mesi_coherence` in `testbenches/tb_mesi_coherence.v`. To check all design sources together without a testbench:

```sh
iverilog -g2001 -Wall -o /tmp/phase1_phase2_all.vvp \
  processor/*.v cache/*.v memory/*.v
```

## 8. Phase 3 — remaining work

| Component or activity | Status |
|---|---|
| Shared bus and coherence transaction serialization | Pending |
| Arbitration between both caches' BusRd, BusRdX and BusUpgr requests | Pending |
| Memory controller / integration layer for shared memory traffic | Pending |
| Connect each processor to its private cache and both caches to the bus | Pending |
| Arbitrate cache fills, dirty evictions and dirty snoop writebacks | Pending |
| System-level testbench for the complete connected system | Pending |
| Concurrent execution and contention testing | Pending |
| Performance statistics and single-core versus dual-core comparison | Pending |

`shared_main_memory` already contains a round-robin arbiter for its two request ports. Phase 3 still needs to decide and implement how the shared bus or memory controller coordinates those ports with dirty snoop writebacks, which may originate from a cache other than the current memory-port requester.

## 9. Instructions for continuing the project

1. Read [Phase 1 integration interfaces](docs/phase1_integration_interfaces.md) and [Phase 2 integration interfaces](docs/phase2_integration_interfaces.md) before coding.
2. Inspect the actual module declarations and handshake behavior in `processor_core.v`, `dual_core_system.v`, `private_cache.v` and `shared_main_memory.v`.
3. Keep existing Phase 1 and Phase 2 modules unchanged unless an identified interface mismatch makes a small, reviewed change necessary.
4. Implement the production bus: arbitrate cache requests, broadcast each transaction to both snoop ports, collect peer state/data and route the response only to its requester.
5. Connect Core 0 to Cache 0 and Core 1 to Cache 1. Keep instruction memory independent for each core.
6. Integrate memory traffic so ordinary fills and evictions, plus dirty writebacks caused by snoops, are accepted and returned without losing or duplicating a transaction.
7. Add and run a focused testbench for every new module. Then rerun all existing testbenches and the combined source compilation.
8. Fix interface or timing mismatches before running final system-level and concurrent-execution tests. Add performance measurements and compare one-core and two-core workloads.

## 10. Important integration notes

### Processor to private cache

The Phase 1 processor-facing signals are `data_request_valid`, `data_request_ready`, `data_request_write`, `data_address[15:0]`, `data_write_data[15:0]`, `data_response_valid`, `data_response_ready` and `data_read_data[15:0]`. `processor_core` holds the request fields until accepted and waits for its response. `private_cache` has corresponding `cpu_request_*` and `cpu_response_*` ports. Connect each core only to its own cache.

### Private cache to backing memory

The cache memory signals are `memory_request_valid`, `memory_request_ready`, `memory_request_write`, `memory_address[15:0]`, `memory_write_data[15:0]`, `memory_response_valid`, `memory_response_ready` and `memory_read_data[15:0]`. These match one `shared_main_memory` request/response port (`request_validN`, `request_readyN`, `request_writeN`, `request_addressN`, `request_write_dataN`, `response_validN`, `response_readyN`, `response_read_dataN`). The requester holds request fields until valid and ready handshake; the response is consumed on response valid and ready. Memory response delay is configurable with `RESPONSE_LATENCY` (default two cycles).

### Phase 3 bus requirements and current boundaries

`private_cache` exposes `bus_request_valid/ready`, `bus_request_type[1:0]`, `bus_request_address[15:0]`, `bus_response_valid/ready`, shared/data-valid/data response fields, and a broadcast snoop interface. Transaction codes are BusRd=`00`, BusRdX=`01` and BusUpgr=`10`. The bus must hold request/response fields stable through their handshakes, capture snoop data before the snooped cache changes state, serialize conflicting operations, and exclude the requester from its peer snoop result.

The Phase 2 coherence testbench includes a small test-only bus and a test-specific route for M-to-S dirty data writeback. It is not a reusable Phase 3 bus and does not resolve production arbitration between both caches' normal memory requests and dirty snoop writebacks. The existing tests therefore verify the cache modules and a two-cache test scenario, not a fully integrated processor/cache/bus system. Phase 3 remains necessary before the complete project can be called finished.
