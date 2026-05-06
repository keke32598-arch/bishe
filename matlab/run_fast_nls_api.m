% run_fast_nls_api.m
function [f0, order] = run_fast_nls_api(audio_path)
    % 1. 读取音频
    [x, Fs] = audioread(audio_path);
    % 提取一小段核心数据 (防超时)
    x = x(1:min(2048, length(x))); 
    
    % 2. 调度你的算法
    estimator = fastF0Nls(length(x), 10, [80/Fs, 400/Fs]);
    [estF0_norm, order] = estimator.estimate(x, 1e-6);
    
    % 3. 返回物理频率
    if isnan(estF0_norm)
        f0 = 0;
    else
        f0 = estF0_norm * Fs;
    end
end