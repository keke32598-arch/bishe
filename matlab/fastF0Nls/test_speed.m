% =======================================================
% 5.3 算法运行速度与精度双重对比 (终极画图版)
% =======================================================
clear; clc; close all;

%% 1. 比赛基本设定
Fs = 44100;           
L_max = 3;            % 伴唱数量设为3
pitchBounds = [80/Fs, 400/Fs]; 

% 【核心考点】：设一个带小数的刁钻真实频率，卡在网格中间
trueF0 = 220.37;
trueOrder = 3;

N_list = [200, 500, 800, 1100, 1400, 1700, 2000];

% 准备 4 个记录本，分别记录两个算法的时间和算出的基频
time_fast = zeros(length(N_list), 1);
time_naive = zeros(length(N_list), 1);
f0_fast_list = zeros(length(N_list), 1);   % 新增：记录Fast算法算出的频率
f0_naive_list = zeros(length(N_list), 1);  % 新增：记录传统算法算出的频率

fprintf('开始执行算法双重对比...\n');

%% 2. 正式开跑
for i = 1:length(N_list)
    N = N_list(i);
    t = (0:N-1)';
    
    cleanSignal = 1.0 * sin(2*pi*1*trueF0/Fs*t) + ...
                  0.5 * sin(2*pi*2*trueF0/Fs*t) + ...
                  0.3 * sin(2*pi*3*trueF0/Fs*t);
    x = cleanSignal + 0.3 * randn(N, 1); % 干扰稍微调小，让精度对比更明显
    
    % --- 选手1：Fast F0 NLS ---
    estimator = fastF0Nls(N, L_max, pitchBounds);
    tic; 
    % 【关键】：强行传入极小的容差 1e-7，逼迫评委掏出放大镜（黄金分割搜索）！
    [estF0_fast_norm, ~] = estimator.estimate(x, 1e-7);
    time_fast(i) = toc; 
    f0_fast_list(i) = estF0_fast_norm * Fs; % 记入账本
    
    % --- 选手2：传统 Naive NLS ---
    F_grid = 5 * N * L_max; 
    minIdx = ceil(F_grid * pitchBounds(1));
    maxIdx = floor(F_grid * pitchBounds(2));
    freqGrid = (minIdx:maxIdx)' / F_grid;
    
    tic; 
    costs = zeros(length(freqGrid), 1);
    for j = 1:length(freqGrid)
        f0 = freqGrid(j);
        Z = zeros(N, 2*L_max);
        for k = 1:L_max
            Z(:, 2*k-1) = cos(2*pi*k*f0*t);
            Z(:, 2*k)   = sin(2*pi*k*f0*t);
        end
        costs(j) = x' * Z * ((Z'*Z) \ (Z'*x));
    end
    [~, maxIdx] = max(costs);
    f0_naive_list(i) = freqGrid(maxIdx) * Fs; % 记入账本
    time_naive(i) = toc; 
    
    fprintf('N=%-4d | Fast: F0=%8.4fHz | Naive: F0=%8.4fHz\n', N, f0_fast_list(i), f0_naive_list(i));
end

%% 3. 画图交卷 (两张图)

% ================= 图1：速度对比折线图 =================
figure('Color', 'w', 'Position', [100, 200, 600, 450]);
plot(N_list, time_naive, '-s', 'LineWidth', 2, 'Color', [0.8500 0.3250 0.0980], 'MarkerFaceColor', [0.8500 0.3250 0.0980]);
hold on;
plot(N_list, time_fast, '-o', 'LineWidth', 2, 'Color', [0 0.4470 0.7410], 'MarkerFaceColor', [0 0.4470 0.7410]);
grid on; xlabel('信号长度 N (个)', 'FontWeight', 'bold'); ylabel('单次运算耗时 (秒)', 'FontWeight', 'bold');
title('Fast NLS 与 传统 NLS 运行速度对比', 'FontWeight', 'bold');
legend('传统 Naive NLS', 'Fast F0 NLS', 'Location', 'northwest');
set(gca, 'FontSize', 11, 'LineWidth', 1.2);

% ================= 图2：精度对比折线图 (你想增加的图) =================
figure('Color', 'w', 'Position', [750, 200, 600, 450]);
% 画真实频率的水平参考线
plot([min(N_list), max(N_list)], [trueF0, trueF0], 'k--', 'LineWidth', 2);
hold on;
% 画传统算法测出的频率 (红线)
plot(N_list, f0_naive_list, '-s', 'LineWidth', 2, 'Color', [0.8500 0.3250 0.0980], 'MarkerFaceColor', [0.8500 0.3250 0.0980]);
% 画Fast算法测出的频率 (蓝线)
plot(N_list, f0_fast_list, '-o', 'LineWidth', 2, 'Color', [0 0.4470 0.7410], 'MarkerFaceColor', [0 0.4470 0.7410]);
hold off;

grid on;
xlabel('信号长度 N (个)', 'FontWeight', 'bold'); 
ylabel('估计基频 F0 (Hz)', 'FontWeight', 'bold');
title('Fast NLS 与 传统 NLS 频率估计精度对比', 'FontWeight', 'bold');
legend('真实基频 (220.37Hz)', '传统 Naive NLS (存在网格误差)', 'Fast F0 NLS (极高精度)', 'Location', 'best');
% 动态调整Y轴范围，让图表更好看
ylim([trueF0-5, trueF0+5]); 
set(gca, 'FontSize', 11, 'LineWidth', 1.2);