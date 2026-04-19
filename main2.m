clc;
clear;
close all;



% Adaptive Speech Perturbation


%% reading input signal 
[x, fs] = audioread('my_voice.wav');
x = x(:,1);
x = x / max(abs(x));

%%setting samples and frames(sample rate -20ms)
frameSize = round(0.020 * fs);        
numFrames = floor(length(x) / frameSize);
x         = x(1 : numFrames * frameSize);
frames    = reshape(x, frameSize, numFrames);

fprintf('Sample rate  : %d Hz\n', fs);
fprintf('Frame size   : %d samples\n', frameSize);
fprintf('Num frames   : %d\n', numFrames);

%% perturbation 

energy      = sum(frames.^2, 1);
alpha       = 0.01 + 0.15 * (energy / (max(energy) + 1e-10));
alphaMatrix = repmat(alpha, frameSize, 1);

rng(123);
noise = randn(size(frames));


perturbed = frames + alphaMatrix .* noise;

%% frame shuffle 
rng(456);
shuffleKey = randperm(numFrames);
scrambledFrames = perturbed(:, shuffleKey);

%% converting back to signal
scrambledSignal = scrambledFrames(:);
scrambledSignal = scrambledSignal / (max(abs(scrambledSignal)) + 1e-10);

audiowrite('scrambled.wav', scrambledSignal, fs);
disp('Scrambled audio saved.');

%% revrse shuffling for reciever 
[~, inverseKey]    = sort(shuffleKey);
descrambledFrames  = scrambledFrames(:, inverseKey);

%% reverse perturbation for reciever
energy_rx      = sum(descrambledFrames.^2, 1);
alpha_rx       = 0.01 + 0.15 * (energy_rx / (max(energy_rx) + 1e-10));
alphaMatrix_rx = repmat(alpha_rx, frameSize, 1);

rng(123);
noise_rx = randn(size(descrambledFrames));

recoveredFrames = descrambledFrames - alphaMatrix_rx .* noise_rx;


recoveredSignal = recoveredFrames(:);
recoveredSignal = recoveredSignal / (max(abs(recoveredSignal)) + 1e-10);

audiowrite('recovered.wav', recoveredSignal, fs);
disp('Recovered audio saved.');

%% display metrics
min_len         = min([length(x), length(scrambledSignal), length(recoveredSignal)]);
orig_t          = x(1:min_len);
scr_t           = scrambledSignal(1:min_len);
rec_t           = recoveredSignal(1:min_len);

mse_scr = mean((orig_t - scr_t).^2);
mse_rec = mean((orig_t - rec_t).^2);
snr_scr = 10*log10(sum(orig_t.^2) / (sum((orig_t - scr_t).^2) + 1e-10));
snr_rec = 10*log10(sum(orig_t.^2) / (sum((orig_t - rec_t).^2) + 1e-10));


fprintf('  RESULTS\n');

fprintf('  MSE  Scrambled : %.6f\n',   mse_scr);
fprintf('  MSE  Recovered : %.6f\n',   mse_rec);
fprintf('  SNR  Scrambled : %6.2f dB  [LOW  = secure]\n', snr_scr);
fprintf('  SNR  Recovered : %6.2f dB  [HIGH = good]\n',   snr_rec);
if     snr_rec > 15, fprintf('  Quality : GOOD\n');
elseif snr_rec >  8, fprintf('  Quality : ACCEPTABLE\n');
else,                fprintf('  Quality : POOR\n');
end


%% Time-domain plots
figure('Name', 'Waveform Comparison', 'Position', [100 100 1100 600]);

subplot(3,1,1);
plot(orig_t); grid on;
title('Original Speech');
xlabel('Samples'); ylabel('Amplitude');

subplot(3,1,2);
plot(scr_t, 'r'); grid on;
title('Scrambled Speech');
xlabel('Samples'); ylabel('Amplitude');

subplot(3,1,3);
plot(rec_t, 'g'); grid on;
title('Recovered Speech');
xlabel('Samples'); ylabel('Amplitude');

sgtitle(sprintf('Secure Voice | SNR Recovered = %.1f dB', snr_rec), ...
        'FontSize', 13, 'FontWeight', 'bold');

%% Spectrogram plots (manual - no toolbox needed)
figure('Name', 'Spectrogram Comparison', 'Position', [100 100 1100 600]);

subplot(3,1,1);
plot_spectrogram(orig_t, fs, 256, 128);
title('Original Speech Spectrogram');

subplot(3,1,2);
plot_spectrogram(scr_t, fs, 256, 128);
title('Scrambled Speech Spectrogram');

subplot(3,1,3);
plot_spectrogram(rec_t, fs, 256, 128);
title('Recovered Speech Spectrogram');

sgtitle('Spectrogram Comparison', 'FontSize', 13, 'FontWeight', 'bold');

%%Play audio
disp('Playing original...');
sound(orig_t, fs); pause(length(orig_t)/fs + 0.5);

disp('Playing scrambled...');
sound(scr_t, fs);  pause(length(scr_t)/fs  + 0.5);

disp('Playing recovered...');
sound(rec_t, fs);  pause(length(rec_t)/fs  + 0.5);

disp('Done!');

%% spectogram
function plot_spectrogram(sig, fs_val, win_size, hop)
    n_w  = (0:win_size-1)';
    win  = 0.54 - 0.46 * cos(2*pi*n_w / (win_size-1));
    nf   = floor((length(sig) - win_size) / hop);
    S    = zeros(win_size/2, nf);
    for i = 1:nf
        idx    = (i-1)*hop + 1;
        fr     = sig(idx:idx+win_size-1) .* win;
        X      = abs(fft(fr));
        S(:,i) = X(1:win_size/2);
    end
    t_ax = (0:nf-1) * hop / fs_val;
    f_ax = (0:win_size/2-1) * fs_val / win_size;
    imagesc(t_ax, f_ax, 20*log10(S + 1e-10));
    axis xy;
    xlabel('Time (s)'); ylabel('Frequency (Hz)');
    colormap jet;
end