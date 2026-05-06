% =======================================================
% 5.2 低信噪比下的抗噪性能测试 (升级版：多维指标可视化)
% =======================================================
clear; clc; close all;

%% 1. 基本参数设置
Fs = 44100;           
N = 1000;             % 既然你增大了N效果好，这里我们默认用 2000
trueF0 = 220.37;         
trueL = 5;            
normF0 = trueF0 / Fs; 
errorThreshold = 5;   % 【新定义】：大误差门限。如果测出来的频率和真实的相差超过 5Hz，就算是一次“严重判断错误”。

%% 2. 伪造纯净信号
t = (0:N-1)';
cleanSignal = zeros(N, 1);
for k = 1:trueL
    amplitude = 1 / k;
    cleanSignal = cleanSignal + amplitude * sin(2 * pi * k * normF0 * t);
end

%% 3. 设置实验变量与记录本 (增加了新的记录本)
snrRange = -10:5:30;  
numTrials = 50;       

rmseList = zeros(length(snrRange), 1);      % 记录 RMSE
errorRateList = zeros(length(snrRange), 1); % 记录 严重错误率 (%)
meanF0List = zeros(length(snrRange), 1);    % 记录 平均测出基频
modeLList = zeros(length(snrRange), 1);     % 记录 测出阶数的众数(最频繁出现的值)

%% 4. 初始化评委系统
estimator = fastF0Nls(N, 15, [80/Fs, 400/Fs]);

%% 5. 正式开始测试
fprintf('开始多维度抗噪性能测试...\n');
for i = 1:length(snrRange)
    currentSNR = snrRange(i);
    
    % 临时记录这 50 次的所有原始数据
    tempEstF0 = zeros(numTrials, 1);
    tempEstL = zeros(numTrials, 1);
    
    for trial = 1:numTrials
        noisySignal = awgn(cleanSignal, currentSNR, 'measured');
        
        % 这里同时获取两个返回值：音高和阶数
        [estF0_norm, estOrder] = estimator.estimate(noisySignal);
        
        if isnan(estF0_norm)
            tempEstF0(trial) = 0; 
            tempEstL(trial) = 0;
        else
            tempEstF0(trial) = estF0_norm * Fs; 
            tempEstL(trial) = estOrder;
        end
    end
    
    % --- 数据统计分析 ---
    % 1. RMSE (均方根误差)
    rmseList(i) = sqrt(mean((tempEstF0 - trueF0).^2));
    
    % 2. 严重错误率 (误差大于5Hz的次数占比)
    errorCount = sum(abs(tempEstF0 - trueF0) > errorThreshold);
    errorRateList(i) = (errorCount / numTrials) * 100;
    
    % 3. 平均测出基频
    meanF0List(i) = mean(tempEstF0);
    
    % 4. 阶数众数 (50次里判断出最多的那个阶数)
    modeLList(i) = mode(tempEstL);
    
        fprintf('SNR = %2d dB | RMSE = %6.2f Hz | 错误率 = %6.2f%% | 平均F0 = %6.2f Hz | 多数判定阶数 = %d\n', ...
        currentSNR, rmseList(i), errorRateList(i), meanF0List(i), modeLList(i));
end

%% 6. 交卷：绘制 2x2 学术级四联图 (全版本兼容版)
figure('Color', 'w', 'Position', [100, 100, 1000, 700]); 
% 如果你需要总标题，可以去掉下面这行的注释
% suptitle('Fast NLS 算法多维度抗噪性能分析'); 

% --- 图1：传统的 RMSE 折线图 ---
subplot(2,2,1);
% 使用 RGB 数组替代十六进制颜色
plot(snrRange, rmseList, '-o', 'LineWidth', 2, 'Color', [0 0.4470 0.7410], 'MarkerFaceColor', [0 0.4470 0.7410]);
grid on; xlabel('信噪比 SNR (dB)'); ylabel('RMSE (Hz)');
title('均方根误差 (RMSE)', 'FontSize', 12);

% --- 图2：错误率柱状图 ---
subplot(2,2,2);
b1 = bar(snrRange, errorRateList, 'FaceColor', [0.8500 0.3250 0.0980], 'EdgeColor', 'k');
grid on; xlabel('信噪比 SNR (dB)'); ylabel('错误率 (%)');
title(['估计失败率 (误差 > ', num2str(errorThreshold), 'Hz)'], 'FontSize', 12);
ylim([0, 100]); 

% --- 图3：平均基频柱状图 (带真实值参考线) ---
subplot(2,2,3);
b2 = bar(snrRange, meanF0List, 'FaceColor', [0.9290 0.6940 0.1250], 'EdgeColor', 'k');
hold on;
% 兼容老版本的水平线画法 (替代 yline)
plot([min(snrRange), max(snrRange)], [trueF0, trueF0], 'r--', 'LineWidth', 2);
text(min(snrRange)+2, trueF0+8, '真实基频 (220.37Hz)', 'Color', 'r', 'FontWeight', 'bold');
hold off;
grid on; xlabel('信噪比 SNR (dB)'); ylabel('平均估计基频 (Hz)');
title('各 SNR 下的平均估计基频', 'FontSize', 12);
ylim([150, 300]); 

% --- 图4：测出阶数柱状图 (带真实值参考线) ---
subplot(2,2,4);
b3 = bar(snrRange, modeLList, 'FaceColor', [0.4940 0.1840 0.5560], 'EdgeColor', 'k');
hold on;
% 兼容老版本的水平线画法 (替代 yline)
plot([min(snrRange), max(snrRange)], [trueL, trueL], 'r--', 'LineWidth', 2);
text(min(snrRange)+2, trueL+0.5, '真实阶数 (L=5)', 'Color', 'r', 'FontWeight', 'bold');
hold off;
grid on; xlabel('信噪比 SNR (dB)'); ylabel('最优模型阶数 (最频次)');
title('各 SNR 下的定阶准确度', 'FontSize', 12);
ylim([0, 10]);