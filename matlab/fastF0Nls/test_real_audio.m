% =======================================================
% 5.4 真实语音场景测试 (语谱图与基频轨迹追踪)
% =======================================================
clear; clc; close all;

%% 1. 导入真实参赛选手 (读取真实语音录音)
% 确保 examples 文件夹里有 roy.wav
filePath = 'examples/roy.wav';
if ~exist(filePath, 'file')
    error('找不到录音文件，请确保路径正确！');
end
[x, Fs] = audioread(filePath);

% 为了图表美观，我们只截取其中一段精华部分 (比如第 0.5秒 到 2.5秒)
start_sample = round(0.5 * Fs);
end_sample = round(2.5 * Fs);
x_seg = x(start_sample:end_sample);

%% 2. 设置评委参数 (处理真实语音的特有配置)
N = 1024;           % 窗口长度：真实语音变化快，每次只能切大约23毫秒的一小块来听
step = 512;         % 步长：每次往后挪 11.5毫秒，让窗口有 50% 的重叠，保证轨迹平滑
L_max = 10;         % 人声极其丰富，谐波数量设宽泛一点 (10阶)
pitchBounds = [80/Fs, 400/Fs]; % 人类男性的发音基频大概在这个范围

estimator = fastF0Nls(N, L_max, pitchBounds);

%% 3. 分段切片，连续追踪
num_frames = floor((length(x_seg) - N) / step) + 1;
f0_track = zeros(num_frames, 1);
time_track = zeros(num_frames, 1);

fprintf('开始分析真实语音信号，共切片 %d 帧，请稍候...\n', num_frames);

for i = 1:num_frames
    % 切出当前这一小块录音
    idx_start = (i-1)*step + 1;
    idx_end = idx_start + N - 1;
    frame = x_seg(idx_start:idx_end);
    
    % 评委打分：开启连续域微调 (容差 1e-6)
    [estF0_norm, ~] = estimator.estimate(frame, 1e-6);
    
    % 记录结果
    if isnan(estF0_norm)
        f0_track(i) = NaN; % 评委认为这一帧是换气声或纯静音
    else
        f0_track(i) = estF0_norm * Fs;
    end
    time_track(i) = (idx_start + N/2) / Fs; % 记录这帧的时间中心
end

fprintf('分析完成！正在绘制超清语谱图...\n');

%% 4. 画图交卷 (学术级超清语谱图 + 轨迹叠加)
figure('Color', 'w', 'Position', [100, 150, 900, 450]);

% 4.1 画出底层语谱图 (背景的彩色条纹)
window = hamming(N);
noverlap = N - step;
nfft = 2048; % FFT点数，让画面更细腻
[~, F, T, P] = spectrogram(x_seg, window, noverlap, nfft, Fs);

% 渲染色彩矩阵
imagesc(T, F, 10*log10(P+1e-10));
axis xy; 
colormap('jet'); % 经典的冷暖色调
caxis([max(10*log10(P(:)))-50, max(10*log10(P(:)))]); % 去除过于杂乱的极低底噪
hold on;

% 4.2 将算出的基频轨迹“纹”在图上 (红色高亮连线)
plot(time_track, f0_track, 'r-o', 'LineWidth', 2, 'MarkerSize', 3, 'MarkerFaceColor', 'r');
hold off;

% 4.3 各种标注修饰
ylim([0, 1500]); % 人声的主要能量都在1500Hz以下，截断显示能看得更清楚
ylabel('频率 (Hz)', 'FontWeight', 'bold', 'FontSize', 12);
xlabel('时间 (秒)', 'FontWeight', 'bold', 'FontSize', 12);
title('真实语音信号语谱图与 Fast NLS 基频追踪轨迹', 'FontWeight', 'bold', 'FontSize', 14);
set(gca, 'FontSize', 11, 'LineWidth', 1.2);

% 加个图例
legend('Fast NLS 估计基频轨迹 (f_0)', 'Location', 'northeast', 'Interpreter', 'latex', 'TextColor', 'r');