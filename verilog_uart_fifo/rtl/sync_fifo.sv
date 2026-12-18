// -----------------------------------------------------------------------------
// sync_fifo.sv
// Parameterized single-clock (synchronous) FIFO.
//
//  * Any DEPTH >= 2 (power of two not required)
//  * Registered read data: rd_data is valid one cycle after an accepted read
//  * full / empty, programmable almost_full / almost_empty, occupancy count
//  * One-cycle overflow / underflow pulses on a write to full / read from empty
//  * Simultaneous read and write are always allowed when the FIFO is neither
//    empty (for the read) nor full (for the write)
//
// Author: Chris-Wu-923  |  License: MIT
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
module sync_fifo #(
    parameter int DATA_WIDTH = 8,
    parameter int DEPTH      = 16,
    parameter int AF_LEVEL   = (DEPTH == 2) ? 2 : DEPTH - 2, // almost_full threshold
    parameter int AE_LEVEL   = (DEPTH == 2) ? 0 : 2,         // almost_empty threshold
    localparam int AW        = (DEPTH > 1) ? $clog2(DEPTH) : 1,
    localparam int CW        = $clog2(DEPTH + 1)
) (
    input  logic                  clk,
    input  logic                  rst_n,        // active-low synchronous reset

    input  logic                  wr_en,
    input  logic [DATA_WIDTH-1:0] wr_data,
    input  logic                  rd_en,
    output logic [DATA_WIDTH-1:0] rd_data,

    output logic                  full,
    output logic                  empty,
    output logic                  almost_full,
    output logic                  almost_empty,
    output logic [CW-1:0]         count,
    output logic                  overflow,     // 1-cycle pulse: write while full
    output logic                  underflow     // 1-cycle pulse: read while empty
);

    // Elaboration-time sanity checks
    initial begin
        if (DATA_WIDTH < 1)                  $fatal(1, "sync_fifo: DATA_WIDTH must be >= 1");
        if (DEPTH < 2)                       $fatal(1, "sync_fifo: DEPTH must be >= 2");
        if (AF_LEVEL < 1 || AF_LEVEL > DEPTH) $fatal(1, "sync_fifo: AF_LEVEL out of range");
        if (AE_LEVEL < 0 || AE_LEVEL >= DEPTH) $fatal(1, "sync_fifo: AE_LEVEL out of range");
    end

    logic [DATA_WIDTH-1:0] mem [DEPTH];
    logic [AW-1:0]         wr_ptr, rd_ptr;

    wire do_wr = wr_en && !full;
    wire do_rd = rd_en && !empty;

    function automatic logic [AW-1:0] next_ptr(input logic [AW-1:0] p);
        next_ptr = (p == AW'(DEPTH - 1)) ? '0 : p + 1'b1;
    endfunction

    // Storage (no reset needed on the data array)
    always_ff @(posedge clk) begin
        if (do_wr) mem[wr_ptr] <= wr_data;
    end

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            wr_ptr    <= '0;
            rd_ptr    <= '0;
            count     <= '0;
            rd_data   <= '0;
            overflow  <= 1'b0;
            underflow <= 1'b0;
        end else begin
            overflow  <= wr_en && full;
            underflow <= rd_en && empty;

            if (do_wr) wr_ptr <= next_ptr(wr_ptr);
            if (do_rd) begin
                rd_ptr  <= next_ptr(rd_ptr);
                rd_data <= mem[rd_ptr];
            end

            case ({do_wr, do_rd})
                2'b10:   count <= count + 1'b1;
                2'b01:   count <= count - 1'b1;
                default: count <= count;
            endcase
        end
    end

    assign full         = (count == CW'(DEPTH));
    assign empty        = (count == '0);
    assign almost_full  = (count >= CW'(AF_LEVEL));
    assign almost_empty = (count <= CW'(AE_LEVEL));

`ifndef SYNTHESIS
    // Simple built-in protocol checks (simulation only)
    // For depth 2^k - 1 the counter cannot encode an out-of-range value.
    if (CW'(DEPTH) != {CW{1'b1}}) begin : g_check_count
        always_ff @(posedge clk) begin
            if (rst_n) begin
                assert (count <= CW'(DEPTH))
                    else $error("sync_fifo: count %0d exceeds DEPTH %0d", count, DEPTH);
            end
        end
    end
    always_ff @(posedge clk) begin
        if (rst_n) begin
            assert (!(full && empty))
                else $error("sync_fifo: full and empty asserted together");
        end
    end
`endif

endmodule
