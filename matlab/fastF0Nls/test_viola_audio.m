% =======================================================
% 5.4.2 真实乐器场景测试 (中提琴颤音与基频追踪)
% =======================================================
clear; clc; close all;

%% 1. 导入真实乐器录音
filePath = 'examples/09viola.flac';
if ~exist(filePath, 'file')
    error('找不到录音文件，请确保路径正确！');
end
[x, Fs] = audioread(filePath);

% 截取前面的精华片段 (比如 0秒 到 4秒，展示连奏和揉弦技巧)
end_sample = min(round(4 * Fs), length(x));
x_seg = x(1:end_sample);

%% 2. 设置评委参数 (针对弦乐器的特有配置)
N = 2048;           % 乐器声音较稳，把窗口拉长一点(约46ms)，提高频率分辨率
step = 512;         % 步长保持较小，为了精准抓取极细微的“揉弦”波动
L_max = 15;         % 【核心修改】：弦乐器的泛音极其丰富，最大谐波数设为 15
pitchBounds = [120/Fs, 800/Fs]; % 中提琴的基频范围大概在 130Hz(C3) 往上

estimator = fastF0Nls(N, L_max, pitchBounds);

%% 3. 分段切片，连续追踪
num_frames = floor((length(x_seg) - N) / step) + 1;
f0_track = zeros(num_frames, 1);
time_track = zeros(num_frames, 1);

fprintf('开始分析中提琴音频，共切片 %d 帧，请稍候...\n', num_frames);

for i = 1:num_frames
    idx_start = (i-1)*step + 1;
    idx_end = idx_start + N - 1;
    frame = x_seg(idx_start:idx_end);
    
    % 评委打分：开启连续域黄金分割微调 (容差 1e-6)
    [estF0_norm, ~] = estimator.estimate(frame, 1e-6);
    
    if isnan(estF0_norm)
        f0_track(i) = NaN;
    else
        f0_track(i) = estF0_norm * Fs;
    end
    time_track(i) = (idx_start + N/2) / Fs;
end

fprintf('分析完成！正在绘制乐器语谱图...\n');

%% 4. 画图交卷 (学术级超清语谱图)
figure('Color', 'w', 'Position', [150, 200, 900, 450]);

window = hamming(N);
noverlap = N - step;
nfft = 4096; % 为了把弦乐的泛音画得更丝滑，FFT点数加大
[~, F, T, P] = spectrogram(x_seg, window, noverlap, nfft, Fs);

% 渲染色彩矩阵
imagesc(T, F, 10*log10(P+1e-10));
axis xy; colormap('jet');
caxis([max(10*log10(P(:)))-60, max(10*log10(P(:)))]); % 弦乐动态范围大，多保留一些底色
hold on;

% 画出基频轨迹 (因为乐器连贯，这里直接用较粗的实线画，不加圆点)
plot(time_track, f0_track, 'r-', 'LineWidth', 2.5);
hold off;

ylim([0, 2500]); % 弦乐泛音高，把Y轴视角拉高到 2500Hz 看多重谐波
ylabel('频率 (Hz)', 'FontWeight', 'bold', 'FontSize', 12);
xlabel('时间 (秒)', 'FontWeight', 'bold', 'FontSize', 12);
title('真实中提琴信号语谱图与 Fast NLS 基频追踪轨迹', 'FontWeight', 'bold', 'FontSize', 14);
legend('Fast NLS 估计基频轨迹 (f_0)', 'Location', 'northeast', 'Interpreter', 'latex', 'TextColor', 'r');
set(gca, 'FontSize', 11, 'LineWidth', 1.2);