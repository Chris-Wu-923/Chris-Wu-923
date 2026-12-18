# matlab_ber_plotter

Monte Carlo bit error rate (BER) simulation of **BPSK** and **Gray-coded QPSK** over an **AWGN** channel, checked against the closed-form result

$$P_b = Q\left(\sqrt{2E_b/N_0}\right)$$

and plotted as a publication-ready, IEEE-style figure (vector PDF + 600 dpi PNG).

- No toolbox needed: the Q-function is computed with `erfc`, so it runs on base MATLAB
- Tested with **MATLAB R2024b**. A GNU Octave command is included below
- Adaptive Monte Carlo: each Eb/N0 point runs until a target number of bit errors is collected (or a bit budget is reached), so low-BER points stay accurate
- Built-in statistical self-test that fails if the simulation drifts from theory
- Results also exported as CSV for Excel, Python or LaTeX/pgfplots

![BER of BPSK and QPSK over AWGN](example_output/ber_bpsk_qpsk_awgn.png)

## Quick start

```matlab
% MATLAB: open the folder and run
r = ber_bpsk_qpsk_awgn();
```

```bash
# GNU Octave from a terminal
octave --no-gui --eval "ber_bpsk_qpsk_awgn('Visible', false);"
```

Output files are written to `output/`:

| File | Contents |
| --- | --- |
| `ber_bpsk_qpsk_awgn.pdf` | Vector figure, 3.5 in wide (IEEE single column), no white margins |
| `ber_bpsk_qpsk_awgn.png` | Same figure at 600 dpi |
| `ber_bpsk_qpsk_awgn.csv` | Eb/N0, theoretical BER, simulated BER, bits and errors per point |

### Example console output (MATLAB R2024b, seed 1)

```text
 Eb/N0 |   theory    |    BPSK sim (bits)       |    QPSK sim (bits)
-------+-------------+--------------------------+--------------------------
   0.0 |  7.8650e-02 |  7.9220e-02 (    1e+06) |  7.8665e-02 (    1e+06)
   2.0 |  3.7506e-02 |  3.7468e-02 (    1e+06) |  3.7453e-02 (    1e+06)
   4.0 |  1.2501e-02 |  1.2527e-02 (    1e+06) |  1.2313e-02 (    1e+06)
   6.0 |  2.3883e-03 |  2.2170e-03 (    1e+06) |  2.3840e-03 (    1e+06)
   8.0 |  1.9091e-04 |  1.8600e-04 (    3e+06) |  1.7833e-04 (    3e+06)
   9.0 |  3.3627e-05 |  3.5857e-05 (  1.4e+07) |  3.1875e-05 (  1.6e+07)
  10.0 |  3.8721e-06 |  4.1500e-06 (    2e+07) |  4.1000e-06 (    2e+07)
```

See the complete 0 to 10 dB sweep in [`example_output/ber_bpsk_qpsk_awgn.csv`](example_output/ber_bpsk_qpsk_awgn.csv).

## Options

All options are name-value pairs:

| Option | Default | Meaning |
| --- | --- | --- |
| `'EbN0dB'` | `0:1:10` | Eb/N0 points in dB |
| `'TargetErrors'` | `500` | Bit errors to collect per point |
| `'MaxBits'` | `2e7` | Upper limit of simulated bits per point |
| `'ChunkBits'` | `1e6` | Bits per vectorized batch (controls memory use) |
| `'Seed'` | `1` | Random seed, for reproducible curves |
| `'OutDir'` | `'output'` | Output folder |
| `'FileName'` | `'ber_bpsk_qpsk_awgn'` | Base name of the output files |
| `'Plot'` | `true` | Create and save the figure |
| `'Visible'` | `true` | Show the figure window (set `false` on servers) |
| `'Verbose'` | `true` | Print the progress table |

For a sweep at 0.5 dB intervals, use positive integer bit and error budgets. Odd QPSK batches include one padding bit that is excluded from the error count.

```matlab
r = ber_bpsk_qpsk_awgn('EbN0dB', 0:0.5:11, 'TargetErrors', 2000, 'MaxBits', 5e8);
```

## Signal model

| | BPSK | QPSK (Gray) |
| --- | --- | --- |
| Mapping | bit 0 → +1, bit 1 → −1 | (b1, b2) → ((1−2b1) + j(1−2b2)) / √2 |
| Energy | Eb = 1 | Es = 1, Eb = Es / 2 |
| Noise | real, variance N0/2 | complex, variance N0/2 per dimension |
| Detector | sign of the real part | sign of the real and imaginary parts |
| Theory | Q(√(2Eb/N0)) | Q(√(2Eb/N0)) |

With Gray coding, each QPSK bit is carried on its own axis, so the per-bit error rate equals BPSK. Seeing both simulations land on the same theoretical curve is the expected result.

## Figure style

- 3.5 in × 2.7 in, IEEE single-column width
- Times New Roman, 9 pt
- Solid colors only: theory in black, BPSK in red, QPSK in blue
- Boxed axes, ticks pointing inward, minor ticks, light grid
- PDF paper size matches the figure, so it can go straight into LaTeX with `\includegraphics`

To restyle, edit the `make_figure` function near the end of `ber_bpsk_qpsk_awgn.m`.

## Self-test

```matlab
% MATLAB
addpath('tests'); test_ber_vs_theory
```

```bash
# Octave
octave --no-gui --eval "addpath('tests'); test_ber_vs_theory"
```

For every Eb/N0 point, the test compares the number of simulated bit errors with the expected binomial count and requires the z-score to be within ±4. It also checks that odd bit budgets are counted correctly and zero-length batches are rejected.

```text
 Eb/N0  scheme  errors  expected   z-score  result
   0.0  BPSK     78629    78649.6    -0.08  ok
   ...
   8.0  QPSK       981      954.5    +0.86  ok

ALL BER CHECKS PASSED
```

## Project layout

```text
matlab_ber_plotter/
├── ber_bpsk_qpsk_awgn.m        % simulation + plotting (single file)
├── tests/
│   └── test_ber_vs_theory.m    % statistical self-test
├── example_output/             % figure and CSV produced by the default run
├── LICENSE
└── README.md
```

## License

MIT. Author: [Chris-Wu-923](https://github.com/Chris-Wu-923)
