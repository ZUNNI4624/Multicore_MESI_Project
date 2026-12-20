# Phase 2 Cache and MESI Integration Interfaces

## Cache organization and address mapping

`private_cache` is a direct-mapped cache with a configurable number of lines.
Each line contains one 16-bit word, its tag, a valid bit, and a 2-bit MESI
state. `CACHE_LINES` must be a power of two from 2 through 16384; `CACHE_ID` is
0 or 1. A line-size parameter is unnecessary because the Phase 1 processor and
memory transfer one 16-bit word per request.

Addresses are 16-bit byte addresses. Word address is `address[15:1]`; address
bit 0 is ignored, consistent with Phase 1 memory. The low `log2(CACHE_LINES)`
word-address bits select the line and the remaining word-address bits form the
tag. There are no byte enables or multiword line fills.

## Cache-to-processor interface

Each cache has one outstanding processor request at a time.

| Signal | Direction at cache | Width | Meaning |
|---|---:|---:|---|
| `cpu_request_valid` | input | 1 | Processor has a load or store |
| `cpu_request_ready` | output | 1 | Cache accepts the request on a rising edge |
| `cpu_request_write` | input | 1 | 1 for store, 0 for load |
| `cpu_address` | input | 16 | Byte address |
| `cpu_write_data` | input | 16 | Store value |
| `cpu_response_valid` | output | 1 | Cache has completed the request |
| `cpu_response_ready` | input | 1 | Processor consumes the response |
| `cpu_read_data` | output | 16 | Read result; zero for a store response |

The processor holds request fields until `cpu_request_ready`. The cache holds
response valid and data until `cpu_response_ready`. A cache hit can respond
without a bus or memory transaction. A miss stalls the processor until the
coherence and, if needed, memory transfer completes.

## Cache-to-Phase-3-bus interface

Each private cache has one request endpoint and one snoop endpoint. A Phase 3
bus should arbitrate request endpoints, broadcast each accepted transaction to
both snoop endpoints, collect snoop results, and return one response to the
requester.

| Signal | Direction at cache | Width | Meaning |
|---|---:|---:|---|
| `bus_request_valid` | output | 1 | Cache requests a coherence transaction |
| `bus_request_ready` | input | 1 | Bus accepts the request |
| `bus_request_type` | output | 2 | BusRd, BusRdX, or BusUpgr |
| `bus_request_address` | output | 16 | Aligned byte address |
| `bus_response_valid` | input | 1 | Bus response for this cache is available |
| `bus_response_ready` | output | 1 | Cache can consume/release that response |
| `bus_response_shared` | input | 1 | A peer held a valid copy |
| `bus_response_data_valid` | input | 1 | Bus has current block data from a peer |
| `bus_response_data` | input | 16 | Data supplied by a dirty peer |
| `bus_snoop_valid` | input | 1 | Bus is broadcasting a transaction |
| `bus_snoop_ready` | output | 1 | Cache accepts the snoop on a rising edge |
| `bus_snoop_type` | input | 2 | Snoop transaction type |
| `bus_snoop_address` | input | 16 | Snoop block address |
| `bus_snoop_requester_id` | input | 1 | ID of transaction originator |
| `bus_snoop_hit` | output | 1 | This cache has the block (excluding requester) |
| `bus_snoop_state` | output | 2 | State observed at snoop handshake |
| `bus_snoop_dirty` | output | 1 | Hit line is Modified |
| `bus_snoop_data` | output | 16 | Current data when dirty, otherwise zero |

Transaction encodings are `00` BusRd, `01` BusRdX, and `10` BusUpgr. The cache
holds a bus request and its fields until ready. The bus must hold response
fields stable until response ready. For a miss whose bus response has no data,
the cache keeps response ready low while it reads backing memory; this locks
the coherence transaction until the line is installed and prevents a later
request from acquiring the same block too early.

The bus should collect snoop hit/state/dirty data while `bus_snoop_valid` is
asserted. A BusRd finding M receives the owner's dirty data; the owner changes
M to S. Before completing that BusRd, the bus must write the dirty data back to
shared memory so the Shared copies are clean. A BusRdX finding M forwards the
dirty data to the requester and invalidates the old owner; the new owner enters
M. For a BusUpgr, the bus invalidates peer copies and returns ownership without
data. The bus must keep a transaction serialized through the requester response
handshake and must route responses only to that requester.

## MESI transitions

`mesi_controller` is a combinational transition/action decoder for one line.
Its inputs are `current_state[1:0]`, `event_code[3:0]`, `bus_shared`, and
`bus_data_valid`; its outputs are `next_state[1:0]`, `bus_request`,
`bus_request_type[1:0]`, `memory_read_required`, `writeback_required`,
`invalidate_line`, `downgrade_line`, and `supply_dirty_data`.

State encoding: I=`00`, S=`01`, E=`10`, M=`11`.

| Event | Current | Action / next state |
|---|---|---|
| Local read hit | M, E, S | Return data; retain state |
| Local write hit | M | Update data; retain M |
| Local write hit | E | Update data; E→M locally |
| Local write hit | S | Issue BusUpgr; remain S until response, then S→M |
| Read miss | I or replacement | Issue BusRd; fill E if unshared, S if shared |
| Write miss | I or replacement | Issue BusRdX; fill and update line in M |
| Snoop BusRd | E | E→S |
| Snoop BusRd | M | Supply dirty data and M→S; bus writes back before completion |
| Snoop BusRd | S | Retain S |
| Snoop BusRdX | S or E | Invalidate line |
| Snoop BusRdX | M | Supply dirty data and invalidate line |
| Snoop BusUpgr | S or E | Invalidate line |
| Dirty replacement | M | Write victim to memory before allocating replacement |

Invalid lines are not hits. A read miss gets E only when the bus reports no
peer copy; otherwise it gets S. Dirty data from a peer can satisfy the miss
without an additional memory read.

## Cache-to-memory interface

The cache memory port matches one port of `shared_main_memory`:

| Signal | Direction at cache | Width | Meaning |
|---|---:|---:|---|
| `memory_request_valid` | output | 1 | Cache has a fill or writeback request |
| `memory_request_ready` | input | 1 | Memory accepts request |
| `memory_request_write` | output | 1 | 1 for dirty writeback, 0 for fill read |
| `memory_address` | output | 16 | Word byte address |
| `memory_write_data` | output | 16 | Dirty victim data |
| `memory_response_valid` | input | 1 | Memory response is available |
| `memory_response_ready` | output | 1 | Cache consumes the response |
| `memory_read_data` | input | 16 | Fill data |

Request fields remain stable until request valid and ready handshake. The
cache then waits for response valid and asserts response ready; read data is
sampled on that response handshake. There is only one outstanding backing
memory request per cache. Dirty evictions use this channel before replacement.

For direct integration, connect cache 0 to shared-memory port 0 and cache 1 to
port 1. A production Phase 3 bus or memory controller must also arbitrate its
M-to-S dirty writebacks with both cache memory request streams. The test-only
coherence bus in `tb_mesi_coherence.v` routes that writeback through an
otherwise idle memory port; it is not a production bus implementation.

## Phase 3 bus connection checklist

1. Connect each core's Phase 1 data request/response interface to its own
   `private_cache` processor port.
2. Arbitrate the two cache bus-request ports and accept only one coherence
   transaction at a time.
3. Broadcast the accepted type, address, and requester ID to both caches.
4. Capture the peer's snoop state and dirty data before the snoop handshake
   edge changes the local MESI state.
5. For BusRd from M, write dirty data to shared memory before returning a
   Shared response. For BusRdX from M, forward the data to the new M owner.
6. Keep response valid and fields stable until the requester asserts response
   ready. Do not start a conflicting transaction before that handshake.
7. Arbitrate dirty snoop writebacks, cache fills, and cache evictions onto the
   shared memory/controller interface without dropping responses.

## Current scope limits

The implementation uses one word per line, full-word loads/stores, one
outstanding CPU request per cache, and one outstanding memory request per
cache. It has no byte masks, multiword bursts, error responses, or retry
signals. The production shared bus is intentionally left to Phase 3; the test
bus exists only to verify the two-cache MESI behavior.
