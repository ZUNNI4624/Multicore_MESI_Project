# Design and Implementation of a Multicore Processor with MESI Cache Coherence

## Overview

This project implements a two-core, 16-bit RISC processor system with a private cache for each core and MESI cache coherence. The cores have independent instruction paths and share data through their caches, a serialized coherence bus, a memory controller, and shared main memory.

When multiple caches hold a word, MESI tracks whether a copy is Modified, Exclusive, Shared, or Invalid. Bus snooping and invalidations prevent a core from using a stale copy after another core writes the word.

## Objectives and features

- Implement two independent processor cores that execute separate programs.
- Support arithmetic, logic, load/store, branch, and jump instructions.
- Provide private direct-mapped caches with tags, valid bits, and per-line MESI state.
- Coordinate reads, ownership requests, invalidation, dirty data forwarding, and writeback.
- Arbitrate cache coherence requests and memory transactions.
- Expose cache, memory, and execution-cycle counters in the integrated system.
- Compare equivalent single-core and dual-core workloads in a simulation benchmark.

## Architecture

The integrated top is `multicore_mesi_system` in `processor/multicore_mesi_system.v`. Each core has its own instruction memory and private cache. The caches connect to `shared_bus`; cache fills and evictions plus bus-originated dirty writebacks pass through `memory_controller` to `shared_main_memory`.

```mermaid
flowchart LR
    C0[Core 0] <-->|instruction path| I0[Instruction Memory 0]
    C1[Core 1] <-->|instruction path| I1[Instruction Memory 1]
    C0 <-->|data requests / responses| P0[Private Cache 0]
    C1 <-->|data requests / responses| P1[Private Cache 1]
    P0 <-->|coherence requests and snoops| B[Shared Coherence Bus<br/>round-robin arbitration]
    P1 <-->|coherence requests and snoops| B
    P0 -->|memory traffic| MC[Memory Controller<br/>three-client arbitration]
    P1 -->|memory traffic| MC
    B -->|dirty writeback| MC
    MC -->|serialized requests / responses| M[Shared Main Memory]
```

`processor/dual_core_system.v` is the Phase 1 two-core wrapper. The full MESI integration top is `processor/multicore_mesi_system.v`.

## Processor and instruction set

The processor uses 16-bit data and 16-bit instructions, eight 16-bit general-purpose registers R0–R7, and a 16-bit byte-addressed program counter. R0 is hardwired to zero. Instruction words are two bytes; sequential instruction fetch advances the PC by two. Each core has an independent combinational-read instruction memory.

Supported instructions are:

| Instruction | Behavior |
|---|---|
| `ADD`, `SUB` | Register arithmetic |
| `AND`, `OR`, `XOR`, `NOT` | Register logic |
| `ADDI` | Add a signed immediate |
| `LD`, `ST` | Load or store a 16-bit word using base plus signed offset |
| `BEQ` | Branch when the compared registers are equal |
| `JMP` | Jump to the encoded target |

The instruction decoder uses opcode bits `[15:12]`. Register and immediate fields are decoded according to the existing Verilog implementation. `ADDI`, `LD`, and `ST` use a signed six-bit immediate, so its positive range is 0 through 31.

## MESI and coherence

Each direct-mapped private cache line contains a tag, 16-bit data word, valid bit, and two-bit MESI state. Cache line count is configurable; the implementation assumes a power-of-two line count. Each line holds one 16-bit word, with byte address bit 0 ignored for word mapping.

| State | Meaning |
|---|---|
| **Modified (M)** | This cache owns the modified current value; memory can be stale. |
| **Exclusive (E)** | This cache has the only clean copy. |
| **Shared (S)** | Multiple caches may hold a clean copy. |
| **Invalid (I)** | The line cannot satisfy a processor access. |

The bus transaction encodings are BusRd=`2'b00`, BusRdX=`2'b01`, and BusUpgr=`2'b10`. A read miss requests BusRd; a write miss requests BusRdX; a write hit on a Shared line requests BusUpgr. BusRd can downgrade a peer copy. BusRdX and BusUpgr invalidate peer copies. Modified data is forwarded on a dirty BusRdX; a dirty BusRd is written to memory before the coherence response completes.

## Module guide

### Processor and memory

| File | Module and responsibility |
|---|---|
| `processor/alu.v` | Combinational ALU operations and zero flag. |
| `processor/register_file.v` | Eight registers, two asynchronous reads, synchronous write, R0 fixed at zero. |
| `processor/control_unit.v` | Combinational opcode-to-control decoding. |
| `processor/instruction_decoder.v` | Opcode, register, immediate, and target field extraction. |
| `processor/instruction_fetch.v` | PC reset, increment, branch/jump selection, and stall hold. |
| `processor/load_store_unit.v` | Effective address and memory request/response control with wait support. |
| `processor/processor_core.v` | Multi-cycle processor FSM and data-memory interface. Exposes an execution-cycle count. |
| `processor/dual_core_system.v` | Two processor instances with separate instruction and data interfaces. |
| `memory/instruction_memory.v` | Configurable instruction array with combinational reads and default program contents. |
| `memory/shared_main_memory.v` | Shared 16-bit memory with two request ports and response delay. |

### Cache and Phase 3 integration

| File | Module and responsibility |
|---|---|
| `cache/private_cache.v` | Direct-mapped data/tag arrays, hit/miss handling, MESI state, allocation, eviction, and hit/miss counters. |
| `cache/mesi_controller.v` | MESI state transitions and coherence actions. |
| `bus/shared_bus.v` | Round-robin arbitration for cache coherence requests, snoop broadcast, requester response routing, and dirty BusRd writeback handshake. |
| `memory/memory_controller.v` | Arbitrates Cache 0, Cache 1, and bus writebacks; routes response to the selected client; counts completed memory reads, writes, and transactions. |
| `processor/multicore_mesi_system.v` | Connects two cores, instruction memories, private caches, bus, memory controller, and shared memory. Exposes PCs, halted/done signals, cache and memory counters, and per-core/system cycle counters. |

## Project structure

```text
Multicore_MESI_Project/
├── README.md
├── bus/
│   └── shared_bus.v
├── cache/
│   ├── mesi_controller.v
│   └── private_cache.v
├── docs/
│   ├── CA Proposal.docx
│   ├── phase1_integration_interfaces.md
│   └── phase2_integration_interfaces.md
├── memory/
│   ├── instruction_memory.v
│   ├── memory_controller.v
│   └── shared_main_memory.v
├── processor/
│   ├── alu.v
│   ├── control_unit.v
│   ├── dual_core_system.v
│   ├── instruction_decoder.v
│   ├── instruction_fetch.v
│   ├── load_store_unit.v
│   ├── multicore_mesi_system.v
│   ├── processor_core.v
│   └── register_file.v
├── scripts/
│   ├── run_synthesis.ps1
│   └── synth_multicore_mesi.ys
├── testbenches/
│   ├── tb_alu.v
│   ├── tb_control_unit.v
│   ├── tb_dirty_busrdx_e2e.v
│   ├── tb_dual_core_system.v
│   ├── tb_instruction_decoder.v
│   ├── tb_instruction_fetch.v
│   ├── tb_instruction_memory.v
│   ├── tb_load_store_unit.v
│   ├── tb_memory_controller.v
│   ├── tb_mesi_coherence.v
│   ├── tb_mesi_controller.v
│   ├── tb_multicore_mesi_system.v
│   ├── tb_phase3_performance.v
│   ├── tb_private_cache.v
│   ├── tb_processor_core.v
│   ├── tb_register_file.v
│   ├── tb_shared_bus.v
│   └── tb_shared_main_memory.v
└── waveforms/
    ├── dirty_busrdx_e2e.vcd
    └── multicore_mesi_system.vcd
```

## Tools

- Verilog-2001 RTL and testbenches.
- Icarus Verilog 13.0 and `vvp` for simulation.
- GTKWave 3.3.128 for VCD viewing.
- MSYS2 UCRT64 environment.
- Yosys synthesis script is provided, but Yosys is not currently available in the checked environment.

## Simulation and testbenches

Run commands from the project root in an MSYS2 UCRT64 terminal:

```sh
cd /c/Users/gs277/Multicore_MESI_Project
```

Example compile and run:

```sh
iverilog -g2001 -s tb_alu -o /tmp/tb_alu.vvp \
  processor/*.v cache/*.v bus/*.v memory/*.v testbenches/tb_alu.v
vvp /tmp/tb_alu.vvp
```

Replace `tb_alu` and its testbench path with another top module and testbench file. Testbench tops are named after their files, for example `tb_dirty_busrdx_e2e` in `testbenches/tb_dirty_busrdx_e2e.v`.

### Verification status

The project previously reported 308 passed and 0 failed across 16 testbenches. Subsequent counter and experiment work expanded the suite to 18 benches. Do **not** treat the expanded suite as a clean regression: Icarus currently has an unresolved abnormal exit in its `ivl.exe` parser/elaborator process. Some generated VVP files run, but that does not prove a successful fresh compile.

The corrected dirty BusRdX test reported **8 passed, 0 failed** when run from a VVP file generated during an abnormal compiler run. It has not yet passed a fresh clean compilation. A full clean 18-testbench regression is pending.

Counters are defined in the RTL as follows: private-cache hit/miss counts increment once per accepted processor data request; memory read/write/total counts increment on completed backing-memory response; per-core execution counts track active core cycles; and system cycles track cycles until both cores halt. The individual testbenches compare several of these counters with reference counts, but the expanded regression is not cleanly verified yet.

### Previously measured benchmark (pending review)

The equivalent workload benchmark previously printed these simulation measurements:

| Configuration | Cycles |
|---|---:|
| Single-core sequential workload | 265 |
| Dual-core concurrent workload | 151 |
| Calculated speedup | 1.755× |

These values are previously measured results and remain pending final review. They are not a completed or independently reviewed performance claim.

## Waveforms

Two VCD files have been generated and confirmed nonempty:

- `waveforms/dirty_busrdx_e2e.vcd`
- `waveforms/multicore_mesi_system.vcd`

They have not yet been inspected in GTKWave. Open them from PowerShell with:

```powershell
C:\msys64\ucrt64\bin\gtkwave.exe waveforms\dirty_busrdx_e2e.vcd
C:\msys64\ucrt64\bin\gtkwave.exe waveforms\multicore_mesi_system.vcd
```

The associated testbenches support optional dumps with `+dump`. For example, after compiling the dirty testbench:

```sh
mkdir -p waveforms
vvp /tmp/tb_dirty_busrdx_e2e.vvp +dump
```

Because fresh Icarus compilation currently exits abnormally, use of a generated VVP file does not establish clean compilation.

## Synthesis

The script `scripts/synth_multicore_mesi.ys` reads the design sources, checks the hierarchy, synthesizes `multicore_mesi_system`, runs `check` and `stat`, then writes `build/multicore_mesi_system_netlist.v`. If Yosys is installed and on `PATH`, run:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\run_synthesis.ps1
```

Yosys was not found in the checked MSYS2 UCRT64 locations. Synthesis has **not** been performed and no synthesized netlist has been produced.

## Known limitations and remaining verification

- `memory_controller` currently uses port 0 of `shared_main_memory` and ties off port 1. It serializes the two cache requesters and bus writeback client to one active transaction, limiting memory throughput.
- Icarus Verilog 13.0’s `ivl.exe` currently exits abnormally (`-1073741819`) during fresh compile attempts. This remains unresolved.
- No Verilator fallback was found in the checked MSYS2 locations.
- Clean compilation and execution of all 18 testbenches remains outstanding.
- Generated VCD files have not been inspected in GTKWave.
- Yosys synthesis and netlist verification remain outstanding.
- The benchmark measurements above need final review; README values are labeled pending review.

## Team

- Zunairah Sarwar (502506)
- Tayyaba Abbasi (504288)
- Sameen Umar (509260)
