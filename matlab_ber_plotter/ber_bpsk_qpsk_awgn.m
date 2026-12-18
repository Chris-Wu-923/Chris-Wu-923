function results = ber_bpsk_qpsk_awgn(varargin)
%BER_BPSK_QPSK_AWGN  Monte Carlo BER of BPSK and Gray-coded QPSK over AWGN.
%
%   RESULTS = BER_BPSK_QPSK_AWGN() simulates BPSK and Gray-coded QPSK over
%   an AWGN channel, compares them with the theoretical bit error rate
%   Pb = Q(sqrt(2*Eb/N0)), and saves an IEEE-style figure (PDF + PNG) and a
%   CSV table to the output folder.
%
%   Name-value options (all optional):
%     'EbN0dB'       Eb/N0 points in dB            (default 0:1:10)
%     'TargetErrors' bit errors to collect / point (default 500)
%     'MaxBits'      max simulated bits / point    (default 2e7)
%     'ChunkBits'    bits simulated per batch      (default 1e6)
%     'Seed'         random seed                   (default 1)
%     'OutDir'       output folder                 (default 'output')
%     'FileName'     base name of output files     (default 'ber_bpsk_qpsk_awgn')
%     'Plot'         make and save the figure      (default true)
%     'Verbose'      print a progress table        (default true)
%
%   RESULTS is a struct with fields EbN0dB, berTheory, berBPSK, berQPSK,
%   bitsBPSK, errBPSK, bitsQPSK, errQPSK.
%
%   Example:
%     r = ber_bpsk_qpsk_awgn('EbN0dB', 0:2:10, 'TargetErrors', 1000);
%
%   No toolbox is required. Runs in MATLAB R2016b+ and GNU Octave 6+.
%
%   Author: Chris-Wu-923   License: MIT

    p = parse_options(varargin{:});
    set_seed(p.Seed);

    EbN0dB  = p.EbN0dB(:).';
    EbN0    = 10.^(EbN0dB / 10);
    nPts    = numel(EbN0dB);
    Qf      = @(x) 0.5 * erfc(x / sqrt(2));        % Gaussian Q-function
    berTheory = Qf(sqrt(2 * EbN0));                % BPSK = Gray QPSK

    errB = zeros(1, nPts);  bitsB = zeros(1, nPts);
    errQ = zeros(1, nPts);  bitsQ = zeros(1, nPts);

    if p.Verbose
        fprintf('\n Eb/N0 |   theory    |    BPSK sim (bits)       |    QPSK sim (bits)\n');
        fprintf('-------+-------------+--------------------------+--------------------------\n');
    end

    for k = 1:nPts
        [errB(k), bitsB(k)] = run_point(@sim_bpsk, EbN0(k), p);
        [errQ(k), bitsQ(k)] = run_point(@sim_qpsk, EbN0(k), p);
        if p.Verbose
            fprintf(' %5.1f | %11.4e | %11.4e (%9.3g) | %11.4e (%9.3g)\n', EbN0dB(k), ...
                berTheory(k), errB(k) / bitsB(k), bitsB(k), errQ(k) / bitsQ(k), bitsQ(k));
        end
    end

    results = struct('EbN0dB', EbN0dB, 'berTheory', berTheory, ...
        'berBPSK', errB ./ bitsB, 'berQPSK', errQ ./ bitsQ, ...
        'bitsBPSK', bitsB, 'errBPSK', errB, 'bitsQPSK', bitsQ, 'errQPSK', errQ);

    if ~exist(p.OutDir, 'dir'), mkdir(p.OutDir); end
    write_csv(fullfile(p.OutDir, [p.FileName '.csv']), results);

    if p.Plot
        make_figure(results, p);
    end
end

% =========================================================================
function [err, bits] = run_point(simFun, EbN0, p)
% Simulate batches until TargetErrors are collected or MaxBits is reached.
    err = 0; bits = 0;
    while err < p.TargetErrors && bits < p.MaxBits
        n = min(p.ChunkBits, p.MaxBits - bits);
        err  = err + simFun(n, EbN0);
        bits = bits + n;
    end
end

function nErr = sim_bpsk(nBits, EbN0)
% BPSK: bit 0 -> +1, bit 1 -> -1, Eb = 1, noise variance N0/2 per dimension.
    b     = rand(1, nBits) > 0.5;
    s     = 1 - 2 * b;
    sigma = sqrt(1 / (2 * EbN0));
    r     = s + sigma * randn(1, nBits);
    nErr  = sum((r < 0) ~= b);
end

function nErr = sim_qpsk(nBits, EbN0)
% Gray-coded QPSK, Es = 1 so Eb = 1/2. Each bit sits on its own axis,
% which is why the BER equals that of BPSK.
    % Pad the final symbol when needed, but count only the requested bits.
    b     = rand(2, ceil(nBits / 2)) > 0.5;
    s     = ((1 - 2 * b(1, :)) + 1j * (1 - 2 * b(2, :))) / sqrt(2);
    N0    = (1 / 2) / EbN0;                         % N0 = Eb / (Eb/N0)
    sigma = sqrt(N0 / 2);
    r     = s + sigma * (randn(size(s)) + 1j * randn(size(s)));
    bHat  = [real(r) < 0; imag(r) < 0];
    nErr  = nnz(bHat ~= b);
    if mod(nBits, 2), nErr = nErr - (bHat(end) ~= b(end)); end
end

% =========================================================================
function make_figure(R, p)
% IEEE single-column style: 3.5 in wide, serif font, solid black/red/blue,
% boxed axes, ticks pointing inward.
    W = 3.5; H = 2.7;                                % inches
    fs = 9;
    fig = figure('Units', 'inches', 'Position', [1 1 W H], 'Color', 'w', ...
                 'Visible', on_off(p.Visible));
    ax = axes('Parent', fig);

    xRange = [min(R.EbN0dB), max(R.EbN0dB)];
    if xRange(1) == xRange(2)
        xRange = xRange + [-1 1];
    end
    EbFine = linspace(xRange(1), xRange(2), 200);
    theoryFine = 0.5 * erfc(sqrt(10.^(EbFine / 10)));   % Q(sqrt(2x))

    semilogy(ax, EbFine, theoryFine, '-', 'Color', [0 0 0], 'LineWidth', 1.2); hold(ax, 'on');
    okB = R.berBPSK > 0;  okQ = R.berQPSK > 0;          % zeros cannot be drawn on a log axis
    semilogy(ax, R.EbN0dB(okB), R.berBPSK(okB), 'o', 'Color', [1 0 0], ...
             'MarkerSize', 8, 'LineWidth', 1.0);
    semilogy(ax, R.EbN0dB(okQ), R.berQPSK(okQ), 's', 'Color', [0 0 1], ...
             'MarkerSize', 4, 'LineWidth', 1.0);
    hold(ax, 'off');

    set(ax, 'FontName', 'Times New Roman', 'FontSize', fs, 'LineWidth', 0.75, ...
            'TickDir', 'in', 'Box', 'on', 'XColor', [0 0 0], 'YColor', [0 0 0], 'XGrid', 'on', 'YGrid', 'on', ...
            'XMinorTick', 'on', 'YMinorTick', 'on', ...
            'XMinorGrid', 'off', 'YMinorGrid', 'off', 'GridLineStyle', ':', ...
            'XLim', xRange + [-1 1] * diff(xRange) * 0.035);
    positive = [theoryFine(theoryFine > 0), R.berBPSK(okB), R.berQPSK(okQ)];
    if isempty(positive), positive = 1e-6; end
    set(ax, 'YLim', [max(realmin, 10^floor(log10(min(positive)))) 1]);

    xlabel(ax, 'E_b/N_0 (dB)', 'FontName', 'Times New Roman', 'FontSize', fs, 'Color', [0 0 0]);
    ylabel(ax, 'Bit error rate', 'FontName', 'Times New Roman', 'FontSize', fs, 'Color', [0 0 0]);
    corner = 'southwest';
    if max(theoryFine) < 0.04, corner = 'northeast'; end
    lg = legend(ax, {'Theory', 'BPSK', 'QPSK (Gray)'}, 'Location', corner);
    set(lg, 'FontName', 'Times New Roman', 'FontSize', fs - 1, 'Box', 'on', ...
            'TextColor', [0 0 0], 'EdgeColor', [0 0 0]);

    % Paper size = figure size, so PDF has no white margins
    set(fig, 'PaperUnits', 'inches', 'PaperSize', [W H], ...
             'PaperPosition', [0 0 W H], 'PaperPositionMode', 'manual');
    base = fullfile(p.OutDir, p.FileName);
    print(fig, [base '.pdf'], '-dpdf');
    print(fig, [base '.png'], '-dpng', '-r600');
    if p.Verbose
        fprintf('\nSaved %s.pdf, %s.png and %s.csv\n', base, base, base);
    end
    if ~p.Visible, close(fig); end
end

function write_csv(fname, R)
    fid = fopen(fname, 'w');
    if fid < 0, error('ber:io', 'Cannot write %s', fname); end
    fprintf(fid, 'EbN0_dB,BER_theory,BER_BPSK,bits_BPSK,errors_BPSK,BER_QPSK,bits_QPSK,errors_QPSK\n');
    for k = 1:numel(R.EbN0dB)
        fprintf(fid, '%.2f,%.6e,%.6e,%d,%d,%.6e,%d,%d\n', R.EbN0dB(k), R.berTheory(k), ...
            R.berBPSK(k), R.bitsBPSK(k), R.errBPSK(k), R.berQPSK(k), R.bitsQPSK(k), R.errQPSK(k));
    end
    fclose(fid);
end

% =========================================================================
function p = parse_options(varargin)
    p = struct('EbN0dB', 0:1:10, 'TargetErrors', 500, 'MaxBits', 2e7, ...
               'ChunkBits', 1e6, 'Seed', 1, 'OutDir', 'output', ...
               'FileName', 'ber_bpsk_qpsk_awgn', 'Plot', true, ...
               'Visible', true, 'Verbose', true);
    if mod(numel(varargin), 2) ~= 0
        error('ber:args', 'Options must be name-value pairs.');
    end
    names = fieldnames(p);
    for i = 1:2:numel(varargin)
        idx = find(strcmpi(varargin{i}, names), 1);
        if isempty(idx)
            error('ber:args', 'Unknown option "%s".', varargin{i});
        end
        p.(names{idx}) = varargin{i + 1};
    end
    for field = {'MaxBits', 'ChunkBits', 'TargetErrors'}
        v = p.(field{1});
        if ~(isnumeric(v) && isreal(v) && isscalar(v) && isfinite(v) && ...
                v >= 1 && v <= flintmax && fix(v) == v)
            error('ber:args', '%s must be a positive integer.', field{1});
        end
        p.(field{1}) = double(v);
    end
    if ~(isnumeric(p.EbN0dB) && isreal(p.EbN0dB) && isvector(p.EbN0dB) && ...
            ~isempty(p.EbN0dB) && all(isfinite(p.EbN0dB)))
        error('ber:args', 'EbN0dB must be a nonempty vector of finite real numbers.');
    end
    p.EbN0dB = double(p.EbN0dB);
end

function set_seed(seed)
    try
        rng(seed, 'twister');
    catch
        rand('seed', seed); randn('seed', seed); %#ok<RAND>
    end
end

function s = on_off(tf)
    if tf, s = 'on'; else, s = 'off'; end
end
