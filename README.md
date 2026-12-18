# Tung-Hsu Wu

I work on digital communications and hardware verification. I build reference models, compare them against RTL, and write tests that show exactly where the two disagree.

Electrical engineering senior at National Taiwan Ocean University · [Research on LDPC decoding](https://arxiv.org/abs/2609.36727)

## Engineering samples

| Project | What to look for | Reproduce |
| :--- | :--- | :--- |
| [Buffered UART and FIFO](https://github.com/Chris-Wu-923/Chris-Wu-923/tree/main/verilog_uart_fifo) | A queue model checks the FIFO cycle by cycle. A separate monitor decodes the serial line and checks recovery after a bad frame. | Verilator 5 · 593,700 FIFO checks and 420 loopback frames |
| [Bit error rate simulation](https://github.com/Chris-Wu-923/Chris-Wu-923/tree/main/matlab_ber_plotter) | Compare BPSK and Gray-coded QPSK against theory at equal energy per bit. Inspect the actual error counts behind each point. | MATLAB · 10 statistical checks across five noise levels |
| [CSV cleanup tool](https://github.com/Chris-Wu-923/Chris-Wu-923/tree/main/python_csv_cleaner) | Normalize dates, refunds and duplicates. A failed conversion keeps the original value and increments the error count. | Python · 25 tests, standard library only |

## A quick check on the simulation

At 4 dB, theory predicts about 12,501 bit errors per million bits. With seed 42, the test counted **12,474 for BPSK** and **12,436 for QPSK**. Both counts were within one standard deviation of the prediction.

[Read the statistical test](https://github.com/Chris-Wu-923/Chris-Wu-923/blob/main/matlab_ber_plotter/tests/test_ber_vs_theory.m) · [Inspect a separate run with seed 1](https://github.com/Chris-Wu-923/Chris-Wu-923/blob/main/matlab_ber_plotter/example_output/ber_bpsk_qpsk_awgn.csv)

## Using these projects

The code and tests above are free under the MIT license. For a larger project, I also offer downloadable kits and custom work.

| Project | Paid download on Gumroad | Custom work on Fiverr |
| :--- | :--- | :--- |
| Digital design | [Verilog Testbench Kit · $19](https://9156094125948.gumroad.com/l/kawjpe) adds AXI4-Lite, a reusable testbench template and a CI workflow. | [RTL and testbenches](https://www.fiverr.com/chris_0923dd/write-verilog-systemverilog-rtl-and-a-self-checking-verilator-testbench) |
| Communications | [BER/FER Plot Kit · $29](https://9156094125948.gumroad.com/l/crfpaq) covers Rayleigh fading, multipath OFDM and LDPC. | [MATLAB and Python simulations](https://www.fiverr.com/chris_0923dd/simulate-debug-and-plot-ber-fft-and-comms-results-in-matlab-or-python) |
| Data cleanup | [Python Data Cleaner Pro · $15](https://9156094125948.gumroad.com/l/nzliwy) compares Excel or CSV lists by key or by amount and date. | [CSV and Excel automation](https://www.fiverr.com/chris_0923dd/clean-csv-or-excel-data-and-automate-invoice-reconciliation-with-python) |

For custom work, send a timing diagram, a reference curve or a few anonymized rows through the relevant Fiverr listing.
