function test_ber_vs_theory()
%TEST_BER_VS_THEORY  Self-check: simulated BER must match Q(sqrt(2Eb/N0)).
%
%   Run from the project folder:
%     MATLAB:  addpath('..'); test_ber_vs_theory        (from tests/)
%     Octave:  octave --no-gui --eval "addpath('tests'); test_ber_vs_theory"
%
%   For each Eb/N0 point, the number of simulated bit errors is compared
%   with the expected count. The tolerance is 4 standard deviations of the
%   binomial error count, so a correct simulator passes essentially always,
%   while a 3 dB or a 1-bit mapping mistake fails clearly.

    here = fileparts(mfilename('fullpath'));
    addpath(fileparts(here));
    outDir = tempname;
    mkdir(outDir);
    cleanup = onCleanup(@() rmdir(outDir,'s')); %#ok<NASGU>

    r = ber_bpsk_qpsk_awgn('EbN0dB', 0:2:8, 'TargetErrors', 2000, ...
                           'MaxBits', 5e6, 'Seed', 42, 'OutDir', outDir, ...
                           'Plot', false, 'Verbose', false);
    nFail = 0;
    fprintf('\n Eb/N0  scheme  errors  expected   z-score  result\n');
    nFail = nFail + check(r.EbN0dB, r.berTheory, r.errBPSK, r.bitsBPSK, 'BPSK');
    nFail = nFail + check(r.EbN0dB, r.berTheory, r.errQPSK, r.bitsQPSK, 'QPSK');

    % Sanity: BER must decrease with Eb/N0
    if any(diff(r.berBPSK) >= 0) || any(diff(r.berQPSK) >= 0)
        fprintf('FAIL: BER is not monotonically decreasing\n'); nFail = nFail + 1;
    end
    % Sanity: the CSV file was written
    if ~exist(fullfile(outDir, 'ber_bpsk_qpsk_awgn.csv'), 'file')
        fprintf('FAIL: CSV not written\n'); nFail = nFail + 1;
    end

    % With one bit per chunk, dropping an incomplete QPSK symbol would
    % report zero errors even when noise dominates the signal.
    odd = ber_bpsk_qpsk_awgn('EbN0dB', -40, 'MaxBits', 301, 'ChunkBits', 1, ...
          'OutDir', outDir, 'Plot', false, 'Verbose', false);
    assert(odd.bitsQPSK == 301 && abs(odd.berQPSK - 0.5) < 0.15);
    % A zero batch size must be rejected before the Monte Carlo loop.
    try
        ber_bpsk_qpsk_awgn('ChunkBits', 0, 'OutDir', outDir);
        error('test:missingError', 'ChunkBits=0 accepted');
    catch ex
        assert(strcmp(ex.identifier, 'ber:args'));
    end

    if nFail == 0
        fprintf('\nALL BER CHECKS PASSED\n');
    else
        error('test:ber', '%d BER check(s) failed', nFail);
    end
end

function nFail = check(EbN0dB, pTh, err, bits, name)
    nFail = 0;
    for k = 1:numel(EbN0dB)
        mu = bits(k) * pTh(k);
        sd = sqrt(bits(k) * pTh(k) * (1 - pTh(k)));
        z  = (err(k) - mu) / sd;
        ok = abs(z) < 4;
        if ok, tag = 'ok'; else, tag = 'FAIL'; nFail = nFail + 1; end
        fprintf(' %5.1f  %-6s %7d  %9.1f  %+7.2f  %s\n', EbN0dB(k), name, err(k), mu, z, tag);
    end
end
