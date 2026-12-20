# Phase 1 Integration Interfaces

## Processor core to private cache

`processor_core` exposes a separate request/response port for one private cache.
`dual_core_system` exposes two copies of this interface, one per core. Connect
each core only to its own private MESI cache.

| Signal | Direction at core | Width | Meaning |
|---|---:|---:|---|
| `data_request_valid` | output | 1 | A load or store request is waiting for acceptance |
| `data_request_ready` | input | 1 | Cache accepts the current request on a rising edge |
| `data_request_write` | output | 1 | 1 for store, 0 for load |
| `data_address` | output | 16 | Byte address, computed from base plus sign-extended immediate |
| `data_write_data` | output | 16 | Store source-register value |
| `data_response_valid` | input | 1 | Cache has completed the accepted request |
| `data_response_ready` | output | 1 | Core is ready to consume the response |
| `data_read_data` | input | 16 | Load data returned by the cache |

The core issues one data request at a time. The cache samples request fields
when `data_request_valid` and `data_request_ready` are both high. The core then
deasserts request valid to prevent duplicate acceptance, while holding address,
operation, and write data stable until the response handshake. The cache must
return a response for both loads and stores. For a load, `data_read_data` must
be valid while both response valid and response ready are high. This response
handshake is adapted internally to the existing LSU completion-ready input.

## Instruction memory

Each core has an independent 16-bit instruction address output and 16-bit
combinational instruction input. Address is a byte address; a 16-bit
instruction at byte address `A` is word `A[15:1]`. Sequential instructions
advance the PC by two bytes. The existing `instruction_memory` module can be
instantiated once per core.

## Private caches to shared main memory

`shared_main_memory` supplies two identical lower-level request/response ports.
These ports are intended for the two private caches or for a shared bus or
memory-controller adapter. Signal suffix `0` and suffix `1` identify the
requester.

| Signal pair | Direction at memory | Width | Meaning |
|---|---:|---:|---|
| `request_valid0/1` | input | 1 each | Request is held until accepted |
| `request_ready0/1` | output | 1 each | At most one requester is accepted per cycle |
| `request_write0/1` | input | 1 each | 1 for write, 0 for read |
| `request_address0/1` | input | 16 each | Byte address |
| `request_write_data0/1` | input | 16 each | Write data |
| `response_valid0/1` | output | 1 each | Response belongs to that requester |
| `response_ready0/1` | input | 1 each | Requester consumes its response |
| `response_read_data0/1` | output | 16 each | Read data, or zero for writes |

The memory accepts one transaction globally at a time. When both ports request,
a round-robin arbiter chooses one and asserts only that port's ready. The other
requester must keep its request fields stable until its own ready handshake.
The selected response is held for its requester until that port asserts
response ready. `RESPONSE_LATENCY` sets the deterministic delay from acceptance
to response (default two cycles). Byte addresses map to 16-bit words using
`address[15:1]`; odd byte addresses select the containing word. Out-of-range
reads return zero and out-of-range writes are ignored.

Reset is synchronous and active high. It clears pending arbitration/response
state and cancels an in-flight operation. Stored memory contents are preserved
across reset. A later shared bus or memory controller can replace this module
while retaining the two request/response port contract.
