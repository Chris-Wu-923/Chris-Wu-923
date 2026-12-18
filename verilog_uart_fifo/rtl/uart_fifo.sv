// -----------------------------------------------------------------------------
// uart_fifo.sv
// Buffered UART: TX FIFO -> uart_tx, and uart_rx -> RX FIFO.
// The host side sees two simple FIFO ports, so it can burst bytes without
// waiting on the serial line.
//
// Author: Chris-Wu-923  |  License: MIT
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
/* verilator lint_off PINCONNECTEMPTY */  // unused status outputs are left open on purpose
module uart_fifo #(
    parameter int CLKS_PER_BIT = 16,
    parameter int TX_DEPTH     = 16,
    parameter int RX_DEPTH     = 16
) (
    input  logic       clk,
    input  logic       rst_n,

    // Host TX side
    input  logic       tx_wr_en,
    input  logic [7:0] tx_wr_data,
    output logic       tx_full,

    // Host RX side (rx_rd_data valid one cycle after rx_rd_en when !rx_empty)
    input  logic       rx_rd_en,
    output logic [7:0] rx_rd_data,
    output logic       rx_empty,
    output logic       rx_overflow,
    output logic       rx_frame_error,

    // Serial pins
    output logic       uart_txd,
    input  logic       uart_rxd
);
    // ---------------- TX path ----------------
    // The FIFO has a registered read port, so a small "skid" stage holds the
    // byte that was just read until uart_tx accepts it.
    logic       txf_empty, tx_ready, tx_valid, txf_rd;
    logic [7:0] txf_data;
    logic       pending;          // a byte is in flight from FIFO to uart_tx

    assign txf_rd   = !txf_empty && !pending && !tx_valid;
    assign tx_valid = pending;

    always_ff @(posedge clk) begin
        if (!rst_n)                    pending <= 1'b0;
        else if (txf_rd)               pending <= 1'b1;
        else if (tx_valid && tx_ready) pending <= 1'b0;
    end

    sync_fifo #(.DATA_WIDTH(8), .DEPTH(TX_DEPTH), .AF_LEVEL(TX_DEPTH - 1), .AE_LEVEL(1)) u_tx_fifo (
        .clk, .rst_n,
        .wr_en(tx_wr_en), .wr_data(tx_wr_data),
        .rd_en(txf_rd),   .rd_data(txf_data),
        .full(tx_full),   .empty(txf_empty),
        .almost_full(), .almost_empty(), .count(), .overflow(), .underflow()
    );

    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (
        .clk, .rst_n,
        .in_valid(tx_valid), .in_data(txf_data), .in_ready(tx_ready),
        .tx(uart_txd), .busy()
    );

    // ---------------- RX path ----------------
    logic       rx_valid;
    logic [7:0] rx_byte;

    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (
        .clk, .rst_n,
        .rx(uart_rxd), .out_valid(rx_valid), .out_data(rx_byte),
        .frame_error(rx_frame_error)
    );

    sync_fifo #(.DATA_WIDTH(8), .DEPTH(RX_DEPTH), .AF_LEVEL(RX_DEPTH - 1), .AE_LEVEL(1)) u_rx_fifo (
        .clk, .rst_n,
        .wr_en(rx_valid),  .wr_data(rx_byte),
        .rd_en(rx_rd_en),  .rd_data(rx_rd_data),
        .full(),           .empty(rx_empty),
        .almost_full(), .almost_empty(), .count(),
        .overflow(rx_overflow), .underflow()
    );
endmodule
/* verilator lint_on PINCONNECTEMPTY */
