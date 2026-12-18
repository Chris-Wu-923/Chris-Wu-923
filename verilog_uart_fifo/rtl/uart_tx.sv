// -----------------------------------------------------------------------------
// uart_tx.sv
// UART transmitter, 8 data bits, no parity, 1 stop bit (8N1), LSB first.
// Valid/ready handshake: a byte is accepted when in_valid && in_ready.
//
// Author: Chris-Wu-923  |  License: MIT
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
module uart_tx #(
    parameter int CLKS_PER_BIT = 16          // = f_clk / baud_rate
) (
    input  logic       clk,
    input  logic       rst_n,
    input  logic       in_valid,
    input  logic [7:0] in_data,
    output logic       in_ready,
    output logic       tx,
    output logic       busy
);
    localparam int CNT_W = $clog2(CLKS_PER_BIT);

    typedef enum logic [1:0] {IDLE, START, DATA, STOP} state_t;
    state_t           state;
    logic [CNT_W-1:0] clk_cnt;
    logic [2:0]       bit_idx;
    logic [7:0]       shreg;

    wire bit_done = (clk_cnt == CNT_W'(CLKS_PER_BIT - 1));

    assign in_ready = (state == IDLE);
    assign busy     = (state != IDLE);

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            state   <= IDLE;
            clk_cnt <= '0;
            bit_idx <= '0;
            shreg   <= '0;
            tx      <= 1'b1;               // line idles high
        end else begin
            clk_cnt <= bit_done ? '0 : clk_cnt + 1'b1;
            unique case (state)
                IDLE: begin
                    tx      <= 1'b1;
                    clk_cnt <= '0;
                    if (in_valid) begin
                        shreg <= in_data;
                        tx    <= 1'b0;     // start bit
                        state <= START;
                    end
                end
                START: if (bit_done) begin
                    tx      <= shreg[0];
                    bit_idx <= '0;
                    state   <= DATA;
                end
                DATA: if (bit_done) begin
                    if (bit_idx == 3'd7) begin
                        tx    <= 1'b1;     // stop bit
                        state <= STOP;
                    end else begin
                        bit_idx <= bit_idx + 1'b1;
                        tx      <= shreg[bit_idx + 1'b1];
                    end
                end
                STOP: if (bit_done) state <= IDLE;
                default: state <= IDLE;
            endcase
        end
    end
endmodule
