# 3×3 Mesh Network-on-Chip (Verilog)

A 2D mesh NoC connecting nine processing elements (PEs), with a SystemVerilog testbench.

## Features

- 3×3 mesh, one 5-port router per PE (North, South, East, West, Local)
- 32-bit flits with valid/ready flow control
- Deterministic XY routing (X first, then Y)
- Wormhole switching with per-packet output locking
- 8-deep FIFO on every router input
- Round-robin arbitration per output
- Output held stable while the receiver is not ready

## Files

| File | Description |
|---|---|
| `noc_top.v` | Top-level wrapper |
| `mesh_interconnect.v` | Creates the nine routers and links them |
| `noc_router.v` | Five-port router and wormhole locking |
| `input_buffer.v` | Input FIFO |
| `routing_unit.v` | XY route calculation |
| `switch_allocator.v` | Grants outputs to inputs |
| `crossbar.v` | 5×5 data switch |
| `round_robin_arbiter.v` | Standalone arbiter, not used by the current design |
| `noc_comprehensive_tb.sv` | Self-checking testbench |

## Topology

```
        x=0        x=1        x=2
y=0   PE0 ────── PE1 ────── PE2
       │          │          │
y=1   PE3 ────── PE4 ────── PE5
       │          │          │
y=2   PE6 ────── PE7 ────── PE8
```

`PE index = y * 3 + x`. Y increases towards the south.

## Packet format

| Bits | Field |
|---|---|
| `[31:30]` | Flit type: `00` head, `01` body, `10` tail |
| `[29:28]` | Destination X (head flit) |
| `[27:26]` | Destination Y (head flit) |
| `[25:0]` | Payload |

Body and tail flits use bits `[29:0]` as payload. A packet needs at least a head and a tail.

## Top-level interface

| Signal | Direction | Width | Description |
|---|---|---|---|
| `clk` | input | 1 | Clock |
| `rst_n` | input | 1 | Active-low asynchronous reset |
| `pe_tx_data` | input | 288 | Flits from the PEs, 32 bits each |
| `pe_tx_valid` | input | 9 | PE has a flit to send |
| `pe_tx_ready` | output | 9 | Network can accept it |
| `pe_rx_data` | output | 288 | Flits to the PEs, 32 bits each |
| `pe_rx_valid` | output | 9 | A flit is available |
| `pe_rx_ready` | input | 9 | PE can accept it |

PE `n` uses data bits `[n*32 +: 32]`. A flit transfers on a rising clock edge when `valid` and `ready` are both high.

## Test coverage

| Test | What it checks |
|---|---|
| FIFO | Reset, underflow, full, overflow, simultaneous read/write, ordering |
| Directed routing | Every direction from the centre router, plus local delivery |
| Boundary routers | Traffic between corner and edge nodes |
| Congestion | Four sources sending to PE8 at once |
| Backpressure | Valid and data held while PE8 is not ready |
| Multi-router | Several packets crossing the mesh at once |

Simulated using Xilinx Vivado. The testbench checks 69 flits and exercises 19 of the 81 source/destination pairs.

## Known limitations

- Single-flit packets are not supported.
- A head flit with destination X or Y equal to 3 blocks its input until reset.
- Mesh size and data width are not fully parameterised, so changing them requires code edits.
- There are no virtual channels, so a blocked packet can stall others behind it.
