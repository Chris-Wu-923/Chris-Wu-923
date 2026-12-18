// -----------------------------------------------------------------------------
// tb_uart_fifo.sv
// Self-checking testbench for the buffered UART (uart_fifo).
//
//  1. Loopback: uart_txd -> uart_rxd. Random bytes are written in bursts into
//     the TX FIFO; every byte must come back out of the RX FIFO in order.
//  2. An independent monitor checks uart_txd every clock against the expected
//     8N1 frame, including the start and stop bits and the bit duration.
//  3. Error injection on uart_rxd: a short glitch must be ignored, a byte with
//     a bad stop bit must raise frame_error and must not reach the RX FIFO.
//
// Author: Chris-Wu-923  |  License: MIT
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
/* verilator lint_off BLKSEQ */  // testbench scoreboards use blocking updates on purpose
module tb_uart_fifo;
    parameter int CLKS_PER_BIT = 8;
    parameter int N_BYTES      = 300;
    parameter int SEED         = 1;
    localparam int BIT_NS      = CLKS_PER_BIT * 10;   // 10 ns clock

    logic clk = 1'b0;
    always #5 clk = ~clk;

    logic       rst_n;
    logic       tx_wr_en, tx_full;
    logic [7:0] tx_wr_data;
    logic       rx_rd_en, rx_empty, rx_overflow, rx_frame_error;
    logic [7:0] rx_rd_data;
    logic       uart_txd, uart_rxd;

    logic       loopback = 1'b1;
    logic       tb_rxd   = 1'b1;
    assign uart_rxd = loopback ? uart_txd : tb_rxd;

    uart_fifo #(.CLKS_PER_BIT(CLKS_PER_BIT), .TX_DEPTH(8), .RX_DEPTH(16)) dut (.*);

    int errors, frame_errors_seen;
    logic [7:0] sent_q[$], mon_q[$];
    int monitored;  // frames independently compared with bytes sent by the host

    task automatic fail(input string msg);
        errors++;
        if (errors <= 10) $display("[%0t] ERROR: %s", $time, msg);
    endtask

    always @(posedge clk) begin
        if (rst_n && rx_frame_error) frame_errors_seen++;
        if (rst_n && rx_overflow)    fail("RX FIFO overflow");
    end

    // ---------------- independent TX line monitor ----------------
    initial begin : tx_monitor
        logic [9:0] frame;
        logic [7:0] expected;
        wait (rst_n);
        forever begin
            @(negedge uart_txd);
            if (mon_q.size() == 0) begin
                fail("monitor: unexpected TX start bit");
                continue;
            end
            expected = mon_q.pop_front();
            frame = {1'b1, expected, 1'b0};
            for (int i = 0; i < 10; i++) begin
                repeat (CLKS_PER_BIT) begin
                    @(negedge clk);
                    if (uart_txd !== frame[i]) begin
                        fail($sformatf("monitor: frame %0d bit %0d mismatch", monitored, i));
                    end
                end
            end
            monitored++;
        end
    end

    // ---------------- RX FIFO reader + scoreboard ----------------
    int  received;
    bit  rd_pending;
    always @(posedge clk) begin
        if (!rst_n) begin
            rd_pending = 0;
        end else begin
            if (rd_pending) begin
                logic [7:0] exp;
                if (sent_q.size() == 0) fail($sformatf("unexpected byte 0x%02h", rx_rd_data));
                else begin
                    exp = sent_q.pop_front();
                    if (rx_rd_data !== exp)
                        fail($sformatf("byte %0d: got 0x%02h expected 0x%02h", received, rx_rd_data, exp));
                end
                received++;
            end
            rd_pending = rx_rd_en && !rx_empty;
        end
    end

    // drive the reader on the falling edge, with random back-pressure
    always @(negedge clk) rx_rd_en <= rst_n && ($urandom_range(0, 3) != 0);

    // ---------------- helpers ----------------
    task automatic send_byte(input logic [7:0] b);
        @(negedge clk);
        while (tx_full) @(negedge clk);
        tx_wr_en   = 1;
        tx_wr_data = b;
        sent_q.push_back(b);
        mon_q.push_back(b);
        @(negedge clk);
        tx_wr_en = 0;
    endtask

    task automatic drive_rx_frame(input logic [7:0] b, input bit good_stop);
        tb_rxd = 0;                 #(BIT_NS);
        for (int i = 0; i < 8; i++) begin tb_rxd = b[i]; #(BIT_NS); end
        tb_rxd = good_stop;         #(BIT_NS);
        tb_rxd = 1;                 #(2 * BIT_NS);
    endtask

    // Waveforms: run the binary with +trace (run_verilator.sh does this when WAVES=1)
    initial if ($test$plusargs("trace")) begin
        $dumpfile("tb_uart_fifo.fst");
        $dumpvars(0, tb_uart_fifo);
    end

    // Bound the entire run, including a transmitter stuck with tx_full high.
    initial begin
        repeat (60 * CLKS_PER_BIT * (N_BYTES + 20)) @(posedge clk);
        $fatal(1, "UART TIMEOUT");
    end

    initial begin
        void'($urandom(SEED));
        rst_n = 0; tx_wr_en = 0; tx_wr_data = 0;
        repeat (4) @(posedge clk);
        @(negedge clk) rst_n = 1;
        $display("tb_uart_fifo: CLKS_PER_BIT=%0d N_BYTES=%0d SEED=%0d", CLKS_PER_BIT, N_BYTES, SEED);

        // ---- 1/2: loopback with bursts and pauses ----
        send_byte(8'h00); send_byte(8'hFF); send_byte(8'h55); send_byte(8'hAA);
        for (int i = 4; i < N_BYTES; i++) begin
            send_byte(8'($urandom));
            if ($urandom_range(0, 15) == 0) repeat ($urandom_range(1, 40 * CLKS_PER_BIT)) @(negedge clk);
        end
        // wait until everything has come back
        wait (received == N_BYTES);
        repeat (CLKS_PER_BIT) @(negedge clk);  // let the last stop bit complete

        if (monitored != N_BYTES || mon_q.size() != 0) begin
            fail($sformatf("monitor saw %0d frames, expected %0d", monitored, N_BYTES));
        end
        if (frame_errors_seen != 0) fail("unexpected framing error during loopback");
        $display("  loopback bytes checked : %0d", received);
        $display("  line monitor frames    : %0d", monitored);

        // ---- 3: error injection on uart_rxd ----
        loopback = 0;
        repeat (4 * CLKS_PER_BIT) @(negedge clk);

        // a glitch shorter than half a bit must be ignored
        tb_rxd = 0; #(BIT_NS / 4); tb_rxd = 1;
        repeat (12 * CLKS_PER_BIT) @(negedge clk);
        if (received != N_BYTES) fail("glitch produced a byte");
        if (frame_errors_seen != 0) fail("glitch produced a framing error");

        // bad stop bit: frame_error, nothing written
        drive_rx_frame(8'hC3, 1'b0);
        repeat (4 * CLKS_PER_BIT) @(negedge clk);
        if (frame_errors_seen != 1) fail($sformatf("frame_error pulses = %0d, expected 1", frame_errors_seen));
        if (received != N_BYTES)   fail("bad frame reached RX FIFO");

        // good frame afterwards must be received
        sent_q.push_back(8'h3C);
        drive_rx_frame(8'h3C, 1'b1);
        repeat (4 * CLKS_PER_BIT) @(negedge clk);
        if (received != N_BYTES + 1) fail("good frame after error was not received");
        $display("  glitch rejected, frame error flagged, recovery OK");

        if (errors == 0) begin
            $display("TEST PASSED");
            $finish;
        end else $fatal(1, "TEST FAILED with %0d error(s)", errors);
    end
endmodule
