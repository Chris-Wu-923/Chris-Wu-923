// -----------------------------------------------------------------------------
// tb_sync_fifo.sv
// Self-checking testbench for sync_fifo.
//
//  * Golden model: a SystemVerilog queue (scoreboard)
//  * Every cycle checks rd_data, count, full, empty, almost_full,
//    almost_empty, overflow and underflow against the model
//  * Directed phase: reset values, fill to full, overflow, drain, underflow
//  * Random phase: bursty traffic with changing read/write probabilities
//  * Functional coverage counters; exits non-zero on any mismatch
//
// Override parameters from the command line, e.g. -GDEPTH=5 -GDATA_WIDTH=12
// Author: Chris-Wu-923  |  License: MIT
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
/* verilator lint_off BLKSEQ */  // testbench scoreboards use blocking updates on purpose
module tb_sync_fifo;
    parameter int DATA_WIDTH  = 8;
    parameter int DEPTH       = 16;
    parameter int AF_LEVEL    = (DEPTH == 2) ? 2 : DEPTH - 2;
    parameter int AE_LEVEL    = (DEPTH == 2) ? 0 : 2;
    parameter int RAND_CYCLES = 20000;
    parameter int SEED        = 1;
    localparam int CW         = $clog2(DEPTH + 1);

    logic                  clk = 1'b0;
    logic                  rst_n;
    logic                  wr_en, rd_en;
    logic [DATA_WIDTH-1:0] wr_data, rd_data;
    logic                  full, empty, almost_full, almost_empty, overflow, underflow;
    logic [CW-1:0]         count;

    always #5 clk = ~clk;

    sync_fifo #(
        .DATA_WIDTH(DATA_WIDTH), .DEPTH(DEPTH), .AF_LEVEL(AF_LEVEL), .AE_LEVEL(AE_LEVEL)
    ) dut (.*);

    // ------------------------------------------------------------------ model
    logic [DATA_WIDTH-1:0] model_q[$];
    logic [DATA_WIDTH-1:0] exp_rd_data;
    bit   exp_rd_valid, exp_overflow, exp_underflow;
    int   errors, checks;
    // coverage
    int   cov_full, cov_empty, cov_overflow, cov_underflow, cov_rw_same, cov_rw_full, cov_reads;

    task automatic check(input bit cond, input string what);
        checks++;
        if (!cond) begin
            errors++;
            if (errors <= 10) $display("[%0t] ERROR: %s", $time, what);
        end
    endtask

    always @(posedge clk) begin
        if (!rst_n) begin
            model_q.delete();
            exp_rd_valid  = 0;
            exp_overflow  = 0;
            exp_underflow = 0;
        end else begin
            // 1) compare DUT outputs (values from before this edge)
            if (exp_rd_valid)
                check(rd_data == exp_rd_data,
                      $sformatf("rd_data=0x%0h expected 0x%0h", rd_data, exp_rd_data));
            check(count        == CW'(model_q.size()),     $sformatf("count=%0d expected %0d", count, model_q.size()));
            check(full         == (model_q.size() == DEPTH), "full flag");
            check(empty        == (model_q.size() == 0),     "empty flag");
            check(almost_full  == (model_q.size() >= AF_LEVEL), "almost_full flag");
            check(almost_empty == (model_q.size() <= AE_LEVEL), "almost_empty flag");
            check(overflow     == exp_overflow,  "overflow pulse");
            check(underflow    == exp_underflow, "underflow pulse");

            // 2) coverage
            if (model_q.size() == DEPTH) cov_full++;
            if (model_q.size() == 0)     cov_empty++;
            if (overflow)                cov_overflow++;
            if (underflow)               cov_underflow++;

            // 3) advance the model with the inputs sampled at this edge
            exp_overflow  = wr_en && (model_q.size() == DEPTH);
            exp_underflow = rd_en && (model_q.size() == 0);
            exp_rd_valid  = 0;
            begin
                bit do_rd = rd_en && (model_q.size() != 0);
                bit do_wr = wr_en && (model_q.size() != DEPTH);
                if (do_rd && do_wr) cov_rw_same++;
                if (rd_en && wr_en && model_q.size() == DEPTH) cov_rw_full++;
                if (do_rd) begin
                    exp_rd_data  = model_q.pop_front();
                    exp_rd_valid = 1;
                    cov_reads++;
                end
                if (do_wr) model_q.push_back(wr_data);
            end
        end
    end

    // ------------------------------------------------------------------ stimulus
    task automatic idle(input int n);
        repeat (n) begin
            @(negedge clk);
            wr_en = 0; rd_en = 0;
        end
    endtask

    task automatic drive(input bit w, input bit r);
        @(negedge clk);
        wr_en   = w;
        rd_en   = r;
        wr_data = DATA_WIDTH'($urandom);
    endtask

    // Waveforms: run the binary with +trace (run_verilator.sh does this when WAVES=1)
    initial if ($test$plusargs("trace")) begin
        $dumpfile("tb_sync_fifo.fst");
        $dumpvars(0, tb_sync_fifo);
    end

    initial begin
        int wp, rp;  // retain the same bias during each 200-cycle burst
        void'($urandom(SEED));
        rst_n = 0; wr_en = 0; rd_en = 0; wr_data = '0;
        repeat (3) @(posedge clk);
        @(negedge clk) rst_n = 1;

        $display("tb_sync_fifo: DATA_WIDTH=%0d DEPTH=%0d AF=%0d AE=%0d SEED=%0d",
                 DATA_WIDTH, DEPTH, AF_LEVEL, AE_LEVEL, SEED);

        // Directed: fill past full (generates overflow), then drain past empty
        repeat (DEPTH + 3) drive(1, 0);
        idle(2);
        repeat (DEPTH + 3) drive(0, 1);
        idle(2);
        // Directed: read and write together while full and while empty
        repeat (DEPTH) drive(1, 0);
        repeat (5) drive(1, 1);
        repeat (DEPTH) drive(0, 1);
        repeat (5) drive(1, 1);
        idle(3);
        // Directed: reset in the middle of traffic
        repeat (DEPTH / 2) drive(1, 0);
        @(negedge clk) rst_n = 0;
        @(negedge clk) rst_n = 1;
        idle(2);

        // Random bursty traffic: change bias every 200 cycles
        for (int i = 0; i < RAND_CYCLES; i++) begin
            if (i % 200 == 0) begin
                wp = $urandom_range(10, 90);
                rp = $urandom_range(10, 90);
            end
            drive($urandom_range(0, 99) < wp, $urandom_range(0, 99) < rp);
        end
        idle(4);

        $display("  checks run       : %0d", checks);
        $display("  reads verified   : %0d", cov_reads);
        $display("  cycles full      : %0d", cov_full);
        $display("  cycles empty     : %0d", cov_empty);
        $display("  overflow pulses  : %0d", cov_overflow);
        $display("  underflow pulses : %0d", cov_underflow);
        $display("  read+write same  : %0d (while full: %0d)", cov_rw_same, cov_rw_full);

        if (cov_full == 0 || cov_empty == 0 || cov_overflow == 0 || cov_underflow == 0 || cov_rw_same == 0)
            begin errors++; $display("ERROR: functional coverage hole"); end

        if (errors == 0) begin
            $display("TEST PASSED");
            $finish;
        end else begin
            $fatal(1, "TEST FAILED with %0d error(s)", errors);
        end
    end

    initial begin
        #(10 * (RAND_CYCLES + 50 * DEPTH + 1000));
        $fatal(1, "TIMEOUT");
    end
endmodule
