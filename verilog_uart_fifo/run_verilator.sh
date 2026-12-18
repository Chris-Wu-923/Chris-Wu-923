#!/usr/bin/env bash
# Build and run every self-checking testbench with Verilator 5 (--binary --timing).
# Usage:  ./run_verilator.sh            run all tests
#         ./run_verilator.sh fifo       FIFO tests only
#         ./run_verilator.sh uart       UART tests only
#         WAVES=1 ./run_verilator.sh    also dump FST waveforms (open with GTKWave)
set -euo pipefail
cd "$(dirname "$0")"

command -v verilator >/dev/null || { echo "verilator not found (need 5.0 or newer)"; exit 1; }
echo "Using $(verilator --version)"

WHICH="${1:-all}"
case "$WHICH" in
    all|fifo|uart) ;;
    *) echo "Usage: $0 [all|fifo|uart]" >&2; exit 2 ;;
esac
BUILD="${BUILD_DIR:-build}"
mkdir -p "$BUILD"
FLAGS=(--binary --timing -j 0 -Wall --assert -Irtl)
[[ "${WAVES:-0}" == "1" ]] && FLAGS+=(--trace-fst)
FAILED=0

run() {   # name top "params" files...
    local name=$1 top=$2 params=$3; shift 3
    echo
    echo "=== $name ==="
    local gflags=()
    for p in $params; do gflags+=("-G$p"); done
    if ! verilator "${FLAGS[@]}" "${gflags[@]}" --top-module "$top" \
            --Mdir "$BUILD/$name" -o "V$name" "$@" > "$BUILD/$name.build.log" 2>&1; then
        echo "BUILD FAILED (see $BUILD/$name.build.log)"; FAILED=1; return
    fi
    local plus=()
    [[ "${WAVES:-0}" == "1" ]] && plus+=(+trace)
    if (cd "$BUILD/$name" && "./V$name" "${plus[@]}") | tee "$BUILD/$name.log"; then
        grep -q "TEST PASSED" "$BUILD/$name.log" || FAILED=1
    else
        FAILED=1
    fi
}

echo
echo "=== lint: RTL only (verilator --lint-only -Wall) ==="
if verilator --lint-only -Wall --top-module uart_fifo rtl/sync_fifo.sv rtl/uart_tx.sv rtl/uart_rx.sv rtl/uart_fifo.sv; then
    echo "lint clean"
else
    echo "LINT FAILED"; FAILED=1
fi
for depth in 2 3; do
    verilator --lint-only -Wall --top-module sync_fifo -GDEPTH=$depth rtl/sync_fifo.sv || FAILED=1
done

FIFO_SRC=(rtl/sync_fifo.sv tb/tb_sync_fifo.sv)
UART_SRC=(rtl/sync_fifo.sv rtl/uart_tx.sv rtl/uart_rx.sv rtl/uart_fifo.sv tb/tb_uart_fifo.sv)

if [[ "$WHICH" == all || "$WHICH" == fifo ]]; then
    run fifo_w8_d16  tb_sync_fifo "DATA_WIDTH=8 DEPTH=16 SEED=1"            "${FIFO_SRC[@]}"
    run fifo_w12_d5  tb_sync_fifo "DATA_WIDTH=12 DEPTH=5 AE_LEVEL=1 SEED=7" "${FIFO_SRC[@]}"
    run fifo_w32_d2  tb_sync_fifo "DATA_WIDTH=32 DEPTH=2 AF_LEVEL=2 AE_LEVEL=0 SEED=3" "${FIFO_SRC[@]}"
    run fifo_w1_d64  tb_sync_fifo "DATA_WIDTH=1 DEPTH=64 SEED=11"           "${FIFO_SRC[@]}"
fi
if [[ "$WHICH" == all || "$WHICH" == uart ]]; then
    run uart_cpb8    tb_uart_fifo "CLKS_PER_BIT=8 SEED=1"                   "${UART_SRC[@]}"
    run uart_cpb27   tb_uart_fifo "CLKS_PER_BIT=27 N_BYTES=120 SEED=5"      "${UART_SRC[@]}"
fi

echo
if [[ $FAILED -eq 0 ]]; then echo "ALL TESTS PASSED"; else echo "SOME TESTS FAILED"; exit 1; fi
