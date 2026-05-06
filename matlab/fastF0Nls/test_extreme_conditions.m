% =======================================================
% 5.5 极端环境与防伪机制测试 (极限边界测试 - 真实语音版)
% =======================================================
clear; clc; close all;

%% 1. 设置评委参数
Fs_target = 44100;    % 我们算法统一使用的标准采样率
N = 2048;             % 针对真实人声，把窗口拉长到 46ms，确保能抓住低音
L_max = 8;            % 男声的泛音比较丰富，最大允许阶数设为 8
pitchBounds = [80/Fs_target, 400/Fs_target]; % 完美覆盖成年男性的基频范围
estimator = fastF0Nls(N, L_max, pitchBounds);

fprintf('=== 开始执行极限与边界测试 (专属素材: lk.m4a) ===\n');

%% 2. 导入你的专属真实语音素材
filePath = 'examples/lk.m4a';
if ~exist(filePath, 'file')
    error('找不到录音文件 examples/lk.m4a，请确认名字和路径没错哦！');
end

[x_real, Fs_real] = audioread(filePath);

% 智能处理1：如果是双声道立体声，我们只取左声道
if size(x_real, 2) > 1
    x_real = x_real(:, 1);
end

% 智能处理2：手机录音通常是 48000Hz，如果和我们的标准不一样，自动重采样对齐
if Fs_real ~= Fs_target
    x_real = resample(x_real, Fs_target, Fs_real);
end

% 智能处理3：自动在你的录音里寻找最响亮的一声（避免截取到开头的静音）
[~, max_idx] = max(abs(x_real));
start_idx = max(1, max_idx - round(N/3)); 
end_idx = start_idx + N - 1;

% 防止截取越界
if end_idx > length(x_real)
    end_idx = length(x_real);
    start_idx = end_idx - N + 1;
end
x_voice = x_real(start_idx:end_idx);

%% 3. 制造三种极端物理环境
t = (0:N-1)';

% 极端情况 1：绝对静音
x1_silence = zeros(N, 1);

% 极端情况 2：纯高斯白噪声
x2_noise = 0.5 * randn(N, 1);

% 极端情况 3：【你的声音】突发中断
x3_sudden_stop = x_voice;
% 模拟灾难现场：从正中间拦腰斩断，后半截全部变成设备故障的杂音
cut_point = round(N * 0.5); 
x3_sudden_stop(cut_point:end) = 0.2 * randn(length(cut_point:N), 1);

%% 4. 让算法去面对这三种极端情况
% 强行传入极小的容差，逼算法使出全力
[estF0_1, order_1] = estimator.estimate(x1_silence, 1e-6);
[estF0_2, order_2] = estimator.estimate(x2_noise, 1e-6);
[estF0_3, order_3] = estimator.estimate(x3_sudden_stop, 1e-6);

%% 5. 画图交卷
figure('Color', 'w', 'Position', [150, 100, 800, 600]);

% --- 图1：绝对静音 ---
subplot(3,1,1);
plot(t, x1_silence, 'k', 'LineWidth', 1.5);
ylim([-1, 1]); grid on;
title('极端测试一：绝对静音', 'FontWeight', 'bold');
ylabel('幅值');
if isnan(estF0_1) && order_1 == 0
    text(N*0.05, 0.5, '【判定成功】：识别为静音 (阶数 L=0)，矩阵未崩溃！', 'Color', 'r', 'FontWeight', 'bold', 'FontSize', 11);
end

% --- 图2：纯白噪声 ---
subplot(3,1,2);
plot(t, x2_noise, 'Color', [0.5 0.5 0.5]);
ylim([-2, 2]); grid on;
title('极端测试二：纯高斯白噪声', 'FontWeight', 'bold');
ylabel('幅值');
if isnan(estF0_2) && order_2 == 0
    text(N*0.05, 1.2, '【判定成功】：拒绝强行拟合，准确判定为无信号 (L=0)！', 'Color', 'r', 'FontWeight', 'bold', 'FontSize', 11);
end

% --- 图3：专属语音突发中断 ---
subplot(3,1,3);
plot(t, x3_sudden_stop, 'b');
ylim([-1.5, 1.5]); grid on;
title('极端测试三：人声突发中断 ', 'FontWeight', 'bold');
xlabel('采样点 (N)'); ylabel('幅值');
if ~isnan(estF0_3)
    text(N*0.05, 1.1, sprintf('【判定成功】：在残缺的专属语音中成功抢救出基频 = %.2f Hz！', estF0_3*Fs_target), 'Color', 'r', 'FontWeight', 'bold', 'FontSize', 11);
end

set(findall(gcf,'-property','FontSize'),'FontSize',11);