// -----------------------------------------------------------------------------
// uart_rx.sv
// UART receiver, 8N1, LSB first. Two-flop synchronizer on the input,
// mid-bit sampling, start-bit glitch rejection and stop-bit framing check.
//
// Author: Chris-Wu-923  |  License: MIT
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
module uart_rx #(
    parameter int CLKS_PER_BIT = 16
) (
    input  logic       clk,
    input  logic       rst_n,
    input  logic       rx,
    output logic       out_valid,      // 1-cycle pulse with a good byte
    output logic [7:0] out_data,
    output logic       frame_error     // 1-cycle pulse: stop bit was 0
);
    localparam int CNT_W = $clog2(CLKS_PER_BIT);
    localparam int HALF  = CLKS_PER_BIT / 2;

    typedef enum logic [1:0] {IDLE, START, DATA, STOP} state_t;
    state_t           state;
    logic [CNT_W-1:0] clk_cnt;
    logic [2:0]       bit_idx;
    logic [7:0]       shreg;
    logic             rx_meta, rx_sync;

    // 2-FF synchronizer (rx is asynchronous to clk)
    always_ff @(posedge clk) begin
        if (!rst_n) {rx_sync, rx_meta} <= 2'b11;
        else        {rx_sync, rx_meta} <= {rx_meta, rx};
    end

    wire bit_done = (clk_cnt == CNT_W'(CLKS_PER_BIT - 1));

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            state       <= IDLE;
            clk_cnt     <= '0;
            bit_idx     <= '0;
            shreg       <= '0;
            out_valid   <= 1'b0;
            out_data    <= '0;
            frame_error <= 1'b0;
        end else begin
            out_valid   <= 1'b0;
            frame_error <= 1'b0;
            unique case (state)
                IDLE: begin
                    clk_cnt <= '0;
                    if (!rx_sync) state <= START;
                end
                START: begin                       // wait half a bit, re-check
                    if (clk_cnt == CNT_W'(HALF - 1)) begin
                        clk_cnt <= '0;
                        bit_idx <= '0;
                        state   <= rx_sync ? IDLE : DATA;   // glitch -> back to IDLE
                    end else clk_cnt <= clk_cnt + 1'b1;
                end
                DATA: begin                        // sample in the middle of each bit
                    if (bit_done) begin
                        clk_cnt <= '0;
                        shreg   <= {rx_sync, shreg[7:1]};
                        if (bit_idx == 3'd7) state <= STOP;
                        else bit_idx <= bit_idx + 1'b1;
                    end else clk_cnt <= clk_cnt + 1'b1;
                end
                STOP: begin
                    if (bit_done) begin
                        clk_cnt <= '0;
                        state   <= IDLE;
                        if (rx_sync) begin
                            out_valid <= 1'b1;
                            out_data  <= shreg;
                        end else frame_error <= 1'b1;
                    end else clk_cnt <= clk_cnt + 1'b1;
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule
