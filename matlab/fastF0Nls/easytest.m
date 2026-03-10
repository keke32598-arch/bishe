% 测试不同信噪比下多频信号的基频估计
clear all;
close all;

% 1. 设置基本参数
samplingFreq = 44100; % 采样率（Hz）
signalDuration = 0.1; % 信号持续时间（秒）- 缩短以加快计算
N = samplingFreq; % 信号长度（样本数）
trueF0 = 220; % 真实基频（Hz）
trueF0CyclesPerSample = trueF0 / samplingFreq; % 真实基频（周期/样本）
amplitude = 0.8; % 基频振幅
harmonicAmplitudes = [0.5, 0.3]; % 谐波振幅（二次谐波和三次谐波）

% 2. 设置不同的信噪比水平（dB）
snrLevels = [5, 15, 25]; % 低、中、高信噪比
nTests = 10; % 每个信噪比测试次数

% 3. 设置 fastF0Nls 参数
L = 15; % 最大谐波次数
pitchBounds = [80/samplingFreq, 400/samplingFreq]; % 基频范围（周期/样本）
f0Res = 0.1/samplingFreq; % 细化容差（周期/样本）

% 4. 存储结果
estimatedF0s = zeros(length(snrLevels), nTests); % 存储估计的基频
errors = zeros(length(snrLevels), nTests); % 存储估计误差

% 5. 生成时间索引
n = 0:N-1; % 时间索引
t = n / samplingFreq; % 时间轴（秒）

% 6. 主测试循环
for i = 1:length(snrLevels)
    snr = snrLevels(i);
    fprintf('测试信噪比: %d dB...\n', snr);
    
    % 生成多频信号（无噪声）
    signal = amplitude * sin(2*pi*trueF0*t);
    signal = signal + harmonicAmplitudes(1) * sin(2*pi*2*trueF0*t);
    signal = signal + harmonicAmplitudes(2) * sin(2*pi*3*trueF0*t);
    signal = signal(:); % 转换为列向量
    
    % 计算信号功率
    signalPower = mean(signal.^2);
    
    % 根据信噪比计算噪声功率
    noisePower = signalPower / (10^(snr/10));
    noiseStd = sqrt(noisePower); % 噪声标准差
    
    for j = 1:nTests
        % 生成噪声
        noise = noiseStd * randn(N, 1);
        x = signal + noise; % 带噪声的信号
        
        % 创建 fastF0Nls 实例并估计基频
        f0Estimator = fastF0Nls(N, L, pitchBounds);
        estimatedF0CyclesPerSample = f0Estimator.estimate(x, f0Res);
        estimatedF0 = estimatedF0CyclesPerSample * samplingFreq; % 转换为 Hz
        
        % 存储结果
        estimatedF0s(i, j) = estimatedF0;
        errors(i, j) = abs(estimatedF0 - trueF0);
    end
end

% 7. 计算统计结果
meanErrors = mean(errors, 2); % 每个信噪比的平均误差
stdErrors = std(errors, 0, 2); % 每个信噪比的误差标准差

% 8. 显示结果
fprintf('\n测试结果:\n');
fprintf('%-15s %-15s %-15s\n', '信噪比 (dB)', '平均误差 (Hz)', '误差标准差 (Hz)');
for i = 1:length(snrLevels)
    fprintf('%-15d %-15.4f %-15.4f\n', snrLevels(i), meanErrors(i), stdErrors(i));
end

% 9. 可视化结果
figure;
bar(meanErrors);
hold on;
errorbar(1:length(snrLevels), meanErrors, stdErrors, 'k.', 'LineWidth', 1.5);
hold off;
set(gca, 'XTick', 1:length(snrLevels), 'XTickLabel', snrLevels);
xlabel('信噪比 (dB)');
ylabel('基频估计误差 (Hz)');
title('不同信噪比下的基频估计误差');
grid on;

% 10. 可视化不同信噪比下的信号和频谱
figure;
for i = 1:length(snrLevels)
    snr = snrLevels(i);
    
    % 生成多频信号
    signal = amplitude * sin(2*pi*trueF0*t);
    signal = signal + harmonicAmplitudes(1) * sin(2*pi*2*trueF0*t);
    signal = signal + harmonicAmplitudes(2) * sin(2*pi*3*trueF0*t);
    signal = signal(:);
    
    % 计算噪声水平
    signalPower = mean(signal.^2);
    noisePower = signalPower / (10^(snr/10));
    noiseStd = sqrt(noisePower);
    noise = noiseStd * randn(N, 1);
    x = signal + noise;
    
    % 绘制信号
    subplot(length(snrLevels), 2, 2*i-1);
    plot(t, x);
    xlabel('时间 (秒)');
    ylabel('幅度');
    title(['信噪比: ', num2str(snr), ' dB - 信号']);
    grid on;
    
    % 绘制频谱
    subplot(length(snrLevels), 2, 2*i);
    fftLength = 2^nextpow2(N);
    spectrum = abs(fft(x, fftLength));
    freqAxis = (0:fftLength-1) * samplingFreq / fftLength;
    plot(freqAxis, spectrum);
    xlim([0, 800]);
    xlabel('频率 (Hz)');
    ylabel('幅度');
    title(['信噪比: ', num2str(snr), ' dB - 频谱']);
    hold on;
    line([trueF0, trueF0], [0, max(spectrum)], 'Color', 'r', 'LineStyle', '--');
    line([2*trueF0, 2*trueF0], [0, max(spectrum)], 'Color', 'r', 'LineStyle', ':');
    line([3*trueF0, 3*trueF0], [0, max(spectrum)], 'Color', 'r', 'LineStyle', ':');
    legend('频谱', '基频', '二次谐波', '三次谐波');
    grid on;
    hold off;
end

% 11. 估计性能分析
%fprintf('\n性能分析:\n');
%for i = 1:length(snrLevels)
   % snr = snrLevels(i);
    %successRate = sum(errors(i, :) < 1) / nTests * 100; % 误差小于1Hz的比例
   % fprintf('信噪比 %d dB: 成功率 = %.1f%%\n', snr, successRate);
%end