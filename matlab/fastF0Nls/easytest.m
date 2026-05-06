% 测试不同信噪比下多频信号的基频估计 - 精度增强版
clear all;
close all;

% 1. 设置基本参数
samplingFreq = 44100; 
signalDuration = 0.2; % 增加信号持续时间以获得更多采样点
N = round(samplingFreq * signalDuration); % 确保 N 与时长匹配
trueF0 = 220; 
trueF0CyclesPerSample = trueF0 / samplingFreq; 
amplitude = 0.8; 
harmonicAmplitudes = [0.5, 0.3]; 

% 2. 设置信噪比
snrLevels = [-5, 5, 10]; 
nTests = 10; 

% 3. 增强精度的参数设置
L = 15; 
pitchBounds = [80/samplingFreq, 400/samplingFreq]; 
% 优化点 1: 将细化容差从 0.1/Fs 降低到 0.001/Fs，提高数值精度
f0Res = 0.001/samplingFreq; 
% 优化点 2: 显式设置更大的 FFT 长度 F（默认是 5*N*L），增加初始网格密度
F_large = 10 * N * L; 

% 4. 存储结果
estimatedF0s = zeros(length(snrLevels), nTests); 
errors = zeros(length(snrLevels), nTests); 

% 5. 生成时间索引
n = (0:N-1)'; 
t = n / samplingFreq; 

% 6. 主测试循环
for i = 1:length(snrLevels)
    snr = snrLevels(i);
    fprintf('正在使用高精度配置测试信噪比: %d dB...\n', snr);
    
    signal = amplitude * sin(2*pi*trueF0*t) + ...
             harmonicAmplitudes(1) * sin(2*pi*2*trueF0*t) + ...
             harmonicAmplitudes(2) * sin(2*pi*3*trueF0*t);
    
    signalPower = mean(signal.^2);
    noisePower = signalPower / (10^(snr/10));
    noiseStd = sqrt(noisePower); 
    
    for j = 1:nTests
        noise = noiseStd * randn(N, 1);
        x = signal + noise; 
        
        % 优化点 3: 构造函数中传入 F_large 以获得更细的初始网格
        f0Estimator = fastF0Nls(N, L, pitchBounds, false, F_large);
        
        % 执行估计
        estimatedF0CyclesPerSample = f0Estimator.estimate(x, f0Res);
        estimatedF0 = estimatedF0CyclesPerSample * samplingFreq; 
        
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