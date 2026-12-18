# verilog_uart_fifo

A parameterized synchronous FIFO in SystemVerilog, a buffered 8N1 UART built on top of it, and self-checking testbenches that run on the free, open-source [Verilator](https://www.veripool.org/verilator/) simulator with one command.

The RTL uses vendor-neutral SystemVerilog. The included regression was run in WSL with Verilator 5.020 and `-Wall --assert`.

## What is inside

| File | Description |
| --- | --- |
| `rtl/sync_fifo.sv` | Single-clock FIFO. Any `DEPTH >= 2` (power of two not required), any `DATA_WIDTH`, registered read port, `full` / `empty`, programmable `almost_full` / `almost_empty`, occupancy `count`, one-cycle `overflow` / `underflow` pulses, built-in simulation assertions |
| `rtl/uart_tx.sv` | UART transmitter, 8N1, LSB first, valid/ready handshake, `CLKS_PER_BIT` parameter |
| `rtl/uart_rx.sv` | UART receiver with 2-flop synchronizer, mid-bit sampling, start-bit glitch rejection, stop-bit `frame_error` |
| `rtl/uart_fifo.sv` | Buffered UART: TX FIFO → `uart_tx`, `uart_rx` → RX FIFO |
| `tb/tb_sync_fifo.sv` | Self-checking FIFO testbench: queue-based scoreboard, directed + constrained-random bursty traffic, functional coverage counters |
| `tb/tb_uart_fifo.sv` | Self-checking UART testbench: serial loopback, independent line monitor, glitch and framing-error injection |
| `run_verilator.sh` | Lints the RTL, builds and runs every test configuration, returns non-zero on any failure (CI friendly) |

## How the FIFO is verified

On every active cycle the testbench compares the flags and count with a SystemVerilog queue. It also checks `rd_data` after each accepted read.

- Directed phase: reset values, fill past full, drain past empty, read and write together while full and while empty, reset in the middle of traffic
- Random phase: 20,000 cycles of bursty traffic whose read/write bias changes every 200 cycles, so the FIFO spends time full, empty and in between
- Coverage counters make sure full, empty, overflow, underflow and simultaneous read/write were all actually hit; a coverage hole fails the test
- Four configurations are run: 8×16, 12×5 (non power of two), 32×2 (minimum depth) and 1×64

The UART tests compare the serial output with the expected start bit, eight data bits and stop bit on every clock. The receiver is also tested with a short glitch, a bad stop bit and a subsequent valid frame.

## Requirements

- Verilator **5.0 or newer** (uses `--binary --timing`)
- A C++ compiler and `make` (installed together with Verilator on most systems)
- Optional: GTKWave to view waveforms

```bash
# Ubuntu / Debian / WSL on Windows
sudo apt install verilator
# macOS
brew install verilator
```

On Windows, run the commands below inside WSL (Ubuntu). Use `bash run_verilator.sh` if the executable bit was lost when copying the files.

## Run

```bash
./run_verilator.sh          # lint + all tests
./run_verilator.sh fifo     # FIFO tests only
./run_verilator.sh uart     # UART tests only
WAVES=1 ./run_verilator.sh  # also write build/<test>/<tb>.fst waveforms for GTKWave
```

### Example output

```text
=== lint: RTL only (verilator --lint-only -Wall) ===
lint clean

=== fifo_w8_d16 ===
tb_sync_fifo: DATA_WIDTH=8 DEPTH=16 AF=14 AE=2 SEED=1
  checks run       : 148566
  reads verified   : 7852
  cycles full      : 3914
  cycles empty     : 3883
  overflow pulses  : 2614
  underflow pulses : 2832
  read+write same  : 3832 (while full: 681)
TEST PASSED
...
=== uart_cpb8 ===
tb_uart_fifo: CLKS_PER_BIT=8 N_BYTES=300 SEED=1
  loopback bytes checked : 300
  line monitor frames    : 300
  glitch rejected, frame error flagged, recovery OK
TEST PASSED
...
ALL TESTS PASSED
```

The six configurations above covered 593,700 FIFO checks, 30,123 accepted reads and 420 loopback frames on Verilator 5.020. To keep the build artifacts outside the project, use `BUILD_DIR="$(mktemp -d)" bash run_verilator.sh`.

## Using the FIFO

```systemverilog
sync_fifo #(
    .DATA_WIDTH (16),
    .DEPTH      (32),
    .AF_LEVEL   (28),   // almost_full  when count >= 28
    .AE_LEVEL   (4)     // almost_empty when count <= 4
) u_fifo (
    .clk, .rst_n,
    .wr_en, .wr_data,
    .rd_en, .rd_data,          // rd_data is valid 1 cycle after an accepted read
    .full, .empty, .almost_full, .almost_empty,
    .count, .overflow, .underflow
);
```

Timing contract:

- A write is accepted on a rising edge when `wr_en && !full`
- A read is accepted on a rising edge when `rd_en && !empty`; the data appears on `rd_data` after that edge
- Reset is synchronous and active low

## Using the UART

Set `CLKS_PER_BIT` to the nearest integer to `f_clk / baud` (at least 2). For example, 50 MHz and 115200 baud gives `CLKS_PER_BIT = 434`.

```systemverilog
uart_fifo #(.CLKS_PER_BIT(434), .TX_DEPTH(16), .RX_DEPTH(16)) u_uart (
    .clk, .rst_n,
    .tx_wr_en, .tx_wr_data, .tx_full,
    .rx_rd_en, .rx_rd_data, .rx_empty, .rx_overflow, .rx_frame_error,
    .uart_txd(UART_TX_PIN), .uart_rxd(UART_RX_PIN)
);
```

## Project layout

```text
verilog_uart_fifo/
├── rtl/
│   ├── sync_fifo.sv
│   ├── uart_tx.sv
│   ├── uart_rx.sv
│   └── uart_fifo.sv
├── tb/
│   ├── tb_sync_fifo.sv
│   └── tb_uart_fifo.sv
├── run_verilator.sh
├── LICENSE
└── README.md
```

## License

MIT. Author: [Chris-Wu-923](https://github.com/Chris-Wu-923)
