classdef fastF0Nls < handle
%
% Computes an estimate of the fundamental frequency from a real-valued
% signal segment.
%
% The signal segment is modelled as
%  data(n) = a_0 + sum_i [ a_i cos(i 2 \pi f_0 n) - b_i sin(i 2 \pi f_0 n)] + e(n)
% 
% where the sum is over L harmonic components. The scalar a_0 is the 
% DC-value. By default this is not included in the model.
%     
% Constructor input:
%
%    N: Signal length (integer, scalar)    
%    
%    L: maximum model number of harmonics (i.e., order) that is expected
%    (positive integer, scalar)
%
%    pitchBounds: Lower and upper bounds on the fundamental frequency in
%           cycles/sample. The lower bound should not be set lower than
%           1/N and the upper bound can at most be 0.5 (i.e., the nyquist 
%           frequency). The bounds are specified as a 1x2 vector, e.g., 
%           [80/samplingFreq 400/samplingFreq].
%
%    DC: Optional (default false).
%          If true, includes a_0 (i.e., a DC-term) in the model
%
%    F: Optional (default 5*N*L)
%           FFT length (integer, scalar). Grid resolution is approximately
%           samplingFreq/F Hz. Do not change this unless you know what 
%           you are doing. If you need a finer resolution of the pitch
%           estimate, please set the tolerance of the 'estimate' method 
%           (see below).
%    
%    epsilon: regularization (default 0.0)
%           Adds epsilon*N to the diagonal of the linear
%           system. Set this to, e.g., 1e-4 if your lowest candidate 
%           fundamental frequency is smaller than 1 cycle/segment.
%    
% returns a fastF0Nls handle.
%
% Methods:
%
%   fastF0Nls.estimate(x, tolerance): 
%          Computes estimates of fundamental frequency and model order.
%       
%       Input:
%    
%           x: signal (vector, length N)    
%           tolerance: (Optional, default is 1/F). Refinement 
%               tolerance in cycles/sample.
%
%       Output:
%          
%           f0: (optional) estimated fundamental frequency in
%               cycles/sample.
%        
%           l: (optional) estimated number of harmonics/model order
% 
%           alpha: (optional) estimated linear parameters organised as
%               [a_0 a_1 ... a_l b_1 ... b_l]
%    
%
%   fastF0Nls.computeCostFunctions(x): Computes all the cost functions for
%   every candidate model order and fundamental frequency.
%
%     Input: 
%    
%           x: signal (vector, length N)    
%
%     Output:
%
%           costFunctionMatrix: a matrix with the objective, size
%               (nPitches x L). NaN indicates that the objective
%               has not been evaluated due to the given pitch_bounds or 
%               because it is only necessary to evalute 
%               f \in [pitchBounds(1), min(pitchBounds(2), 0.5/l)] for the
%               model orders l = 1,...,L.
%
%           fullPitchGrid: (optional) values for the frequency grid 
%               (real, size nPitches x 1)
%
% Based on the papers:
%
%      Fast fundamental frequency estimation: Making a statistically 
%      efficient estimator computationally efficient. Nielsen, Jesper Kj忙r;
%      Jensen, Tobias Lindstr酶m; Jensen, Jesper Rindom; Christensen, 
%      Mads Gr忙sb酶ll; Jensen, S酶ren Holdt. In: Signal Processing, 135, 
%      2017, pp. 188-197.
%
%      and
%
%      Bayesian Model Comparison With the g-Prior. Nielsen, Jesper Kj忙r; 
%      Christensen, Mads Gr忙sb酶ll; Cemgil, Ali Taylan; Jensen, S酶ren 
%      Holdt. In: IEEE Transactions on Signal Processing, 62 (1), 2014, 
%      pp. 225-238.
%
% Example (analyse speech):
%
% % load the mono speech signal
% [speechSignal, samplingFreq] = audioread('roy.wav');
% nData = length(speechSignal);
%
% % set up
% segmentTime = 0.025; % seconds
% segmentLength = round(segmentTime*samplingFreq); % samples
% nSegments = floor(nData/segmentLength);
% f0Bounds = [80, 400]/samplingFreq; % cycles/sample
% f0Res = 0.1/samplingFreq; % cycles/sample
% maxNoHarmonics = 15;
% f0Estimator = fastF0Nls(segmentLength, maxNoHarmonics, f0Bounds);
%
% % do the analysis
% idx = 1:segmentLength;
% f0Estimates = nan(1,nSegments); % cycles/sample
% for ii = 1:nSegments
%     speechSegment = speechSignal(idx);
%     f0Estimates(ii) = f0Estimator.estimate(speechSegment, f0Res);
%     idx = idx + segmentLength;
% end
%
% Authors:  
%      Jesper Kj忙r Nielsen
%      Tobias Lindstr酶m Jensen
% 
% This file was obtained from https://github.com/jkjaer/fastF0Nls. Please
% visit this page for more information on, e.g., licensing.
%
    
  
    % 这一块的参数只能在构造函数（系统开机时）设置 //SetAccess=immutable设置属性为不可修改
    properties (SetAccess=immutable) %整个函数的地基，包含所有参数，设定和中间计算结果
        N % 每次处理的音频片段包含多少个采样点（比如一段切了 400 个点的数据）。
        L % 系统最多考虑多少个谐波。比如 L=10，就是说这声音最多由 10 个频率叠加而成。
        F % FFT（快速傅里叶变换）的长度。数字越大，初筛时的频率刻度越细。
        pitchBoundsOuter = [    0.0 0.5] 
        % 音高频率的物理极限范围，无论你怎么设，都不能超出 0 到 0.5（归一化频率，0.5代表奈奎斯特频率，即采样率的一半）。
        % default values (默认值参数)
        epsilon = 0.0         %正则化参数。在矩阵计算时，为了防止出现“除以 0”的数学灾难，稍微加一点点极小的值保底
        dcIsIncluded = false  %是否把直流分量（DC，比如麦克风自带的静态电流偏移）算进模型里。默认不算（false）。
        epsilon_ref = 0.0     % 在最后找精确频率时用的正则化参数。
        
        % Precomputed quantities（预计算量）
        crossCorrelationVectors % 【预存公式 1】：互相关向量。
        Gamma1                  % 【预存公式 2】：各种复杂矩阵的提前计算结果。
        Gamma2                  % 【预存公式 3】：同上。这三个是整个系统“Fast(快)”的绝对核心，提前把耗时的矩阵算好存起来，比赛时直接抄答案！
        fftShiftVector          % 【偏移校准器】：为了抵消时间索引不对称带来的相位误差，提前算好的一组复数偏移量。
    end
    %SetAccess=private 设置访问权限 = 私有，意味着外界（比如在写脚本调用它时）只能看，不能直接去改它的值。
    properties (SetAccess=private)
        pitchBounds  % 精确的边界，虽然上面有个绝对边界，但可以指定一个更小的范围（比如只在 80Hz 到 400Hz 之间找人声）。
        fullPitchGrid % 网格，根据上面的范围，提前画好的一个个频率网格（比如 80.1Hz, 80.2Hz...），在这些格子上选频率。
        validFftIndices % 这些网格在 FFT 数组里对应的具体位置编号。
        defaultRefinementTol % 默认精校容差：最后微调时，默认要精确到小数点后几位。
        refinementTol % 精校容差
        gPriorParam = 3 %贝叶斯统计里用到的“g-prior”参数。可以理解为某种评分标准。
        logPitchPdfs  % 各个候选基频对应的“概率密度分布”。也就是每个频率看起来有多像真实的基频。
        logModelPmf % 这是一个数组，记录了“这声音有 1 个谐波”、“有 2 个谐波”...一直到 L 个谐波的各自概率有多大。
        dataPowerRegParam = 5e-3; % 防静音误判门槛：如果进来的音频声音太小（能量太低），系统就会倾向于认为这是纯噪音，直接判 0 阶
        % 计算结果
        estPitch % 冠军！你就是那个基频！
        estOrder % 你是最佳幕后！你就是谐波次数！
    end

    methods %（原神启动！开始计算！） 
        % 这就是构造函数，每次新建一个探测器都会执行这里
        function obj = fastF0Nls(N, L, pitchBounds, varargin)
            % ==========================================
            % 第一部分：检查导演组给的“比赛规则”对不对 (参数校验)
            % ==========================================
            % 合法输入
            
            % 检查有没有传入额外的可选参数（varargin）
            if length(varargin) >= 1
                if islogical(varargin{1}) %判断这个第 4 个参数是不是布尔类型（true/false）
                    obj.dcIsIncluded = varargin{1};% 【设置规则】：要不要算上环境底噪（直流分量）
                else
                    error('Argument 4 is not of type logical (true/false)')%不是的话，报错，第四个元素不对
                end
            end
            % 检查网格密度 F
            if length(varargin) >= 2 %看看是不是还有一个第五个参数
                if isscalar(varargin{2}) %如果是单个数值
                    obj.F = varargin{2}; %直接赋个F
                else
                    error('Argument 5 is not a scalar')
                end
            else
                obj.F = 5*N*L; %要是没有这个外来参数或者这个参数错误，就直接用默认值
            end
            obj.defaultRefinementTol = 1/obj.F;
            %用这个F去算我们的细查精度，1/F这个精度已经非常可观了，
            
            %看看有没有人为规定正则化参数（第六个参数）
            if length(varargin) >= 3
                if isscalar(varargin{3})
                    obj.epsilon = varargin{3};
                else
                    error('Argument 6 is not a scalar')
                end
            end
            
            %再输多了直接不干了
            if length(varargin) > 4
                error('Too many input arguments')
            end
            
            %下面检查N、L，这俩是必要的
            if ~isscalar(N)
                error('Input argument N is not a scalar')
            else
                obj.N = N;
            end
            if ~isscalar(L)
                error('Input argument L is not a scalar')
            else
                obj.L = L;
            end
            
            % 【重点防呆区】：检查指定的频率搜索范围（pitchBounds）
            % check the pitch bounds
            if ~ (isvector(pitchBounds) && length(pitchBounds) == 2) 
                error(['Input argument pitchBound must be a 2-' ...
                       'vector.']);% 范围必须是俩数，比如 [最低音, 最高音]，isvector检查是不是向量，length检查是不是两个数
            elseif pitchBounds(1) < obj.pitchBoundsOuter(1) || ...
                pitchBounds(2) > obj.pitchBoundsOuter(2)
                %检查当前传入的搜索范围，是否超出了构造函数里预先设定的最大允许范围，如果超出就直接报错。不能小于下限，不能高于上限
                error(['Input argument pitchBounds must be within the ' ...
                       'bounds specified in the constructor (at ' ...
                       'least [0.0 0.5]).']);%报错：搜索范围必须在构造时指定的边界内，且至少是 [0.0 0.5]。
            elseif pitchBounds(2) <= pitchBounds(1)
                error(['The upper pitch bound must be bigger than the', ...
                    ' bigger than the lower pitch bound.']);
                % 高频要大于低频，不能反着写
            elseif pitchBounds(1)*L >= obj.pitchBoundsOuter(2)
                error(['The lower pitch bound or the maximum model', ...
                    ' order is too big. Their product must be smaller', ...
                    ' than 1/2.']);
                % 防混叠：最低基频乘以谐波数不能超出极限（奈奎斯特）不然就采样混叠了
            else
                obj.pitchBounds = pitchBounds;
                %检查完毕！启动！
            end
            
            % 一个温馨提示：如果搜的频率太低，一个周期都录不完，系统可能会算不准
            if pitchBounds(1) < 1/N && obj.epsilon == 0.0
                warning(['The lower pitch bound is set lower than one '...
                    ' period/segment. Inaccurate results might be '...
                    'produced - especially if you do not set the'...
                    ' regularisation parameter.']);
            end
            % ==========================================
            % 第二部分：疯狂“做小抄” (核心预计算，系统跑得快的终极秘密)
            % ==========================================
            F = obj.F;
            minFftIndex = ceil(F*pitchBounds(1));% 算一下最低音的起始坐标
            maxFftIndex = floor(F*pitchBounds(2));% 最高音的结束坐标
            obj.validFftIndices = (minFftIndex:maxFftIndex)';% 把中间有效的网格编号都挑出来
            obj.fullPitchGrid = obj.validFftIndices/F;% 换算成真正的物理频率网格（比如 80.1Hz, 80.2Hz...）
            nPitches = length(obj.fullPitchGrid);% 数一数一共有多少个候选频率
            
            % 预计算互相关向量 (cross-correlation vectors)
            % 提前把所有可能频率的三角函数（sin）关系算好，做成模板。
            % 只要拿到音频，直接拿这个模板去套，省去了海量的乘法运算。
            obj.crossCorrelationVectors = ...
                [N*ones(1, nPitches)/2 + N*obj.epsilon;...
                sin(pi*(1:2*L)'*obj.fullPitchGrid'*N)./...
                (2*sin(pi*(1:2*L)'*obj.fullPitchGrid'))];
            %这是在预计算一组谐波基函数矩阵，前一行是直流偏置，后一大段是各次谐波的正弦核，用来快速拟合信号的谐波结构，从而加速后续基频搜索。
           
            
            % 预计算 FFT 相位偏移纠正向量
            % 因为数学处理时为了方便，我们把时间轴的零点定在了中间（对称时间），
            % 这里需要一个复数向量，把 FFT 算出来的结果“拧”回正确的相位。
            obj.fftShiftVector = ...
                exp(1i*2*pi*(0:ceil(F/2)-1)'*(N-1)/(2*F));
            %它提前算出频域做 fftshift 时需要乘的相位因子，存到 obj.fftShiftVector 里，后面直接复用，避免重复计算，用来提速。
            
            
            
            % 计算 Gamma 矩阵
            % 这是这篇论文最核心的数学加速技巧。普通算法在求最优解时需要做大量的矩阵求逆（极度耗时）。
            % 作者发现这些矩阵具有特殊的 Toeplitz-Hankel 结构。
            % 利用互相关向量与谐波结构，预计算具有 Toeplitz-Hankel 结构的 Gamma1/Gamma2 矩阵
            % 这个 computeGamma 函数就是根据网格，提前把极其复杂的求逆逆运算化简，
            % 生成了 Gamma1 和 Gamma2 字典。正式打分时，直接查这两个字典就能出结果。
            [obj.Gamma1, obj.Gamma2] = computeGamma(L, F, pitchBounds, ...
                obj.crossCorrelationVectors, nPitches, ...
                obj.validFftIndices, ...
                obj.dcIsIncluded);
            %后面估计基频时，直接用这两个矩阵做快速代数运算，不用每次重新构建复杂的谐波拟合模型，大幅减少实时计算量。
            
            
        end
        
        %成本函数计算
        % 计算所有可能基频和谐波数量的“得分”
        function varargout = computeCostFunctions(obj, x)
            % 把音频信号 x 丢进去，让系统算出所有候选频率、所有阶数的匹配分数，再把结果全部打包输出。
            %obj就是前面建好的那个 “基频探测器” 本身，里面存着所有预计算好的小抄（Gamma、网格、参数）。
            %x是要处理的一小段音频
            %varargout是 MATLAB 里的 “可变输出”，可以把输给它的所有参数都接住

            % ==========================================
            % 第一步：选手安检 (输入校验)
            % ==========================================
            % 看看进来的这段声音(x)，长度是不是符合咱们最初设定的标准(obj.N)
            if ~isvector(x) && length(x) == obj.N
                error(['First argument x must be vector of ' ...
                               'length N=', num2str(obj.N)]);
            %检查x是一个形状，长度都正确的向量。防呆校验
            end
            x = reshape(x, obj.N, 1); 
            % 排好队：不管x是横着进来的还是竖着进来的，统统强行按成“列向量”（排成一竖列），方便后面矩阵运算。
            
            % ==========================================
            % 第二步：掏出小抄，开始疯狂打分
            % ==========================================
            % 这里是海选的核心！它调用了一个外部的私有打分机器 `computeAllCostFunctions`。
            % 仔细看它传进去的参数，除了选手的声音(x)和伴唱数(obj.L)，
            % 剩下的全是在上一块(构造函数)里熬夜做好的“小抄”！
            % 包括：海选网格(fullPitchGrid)、偏移校准(fftShiftVector)、 Gamma矩阵等。     
            varargout{1} = computeAllCostFunctions(x, obj.L, ...
            	obj.fullPitchGrid, obj.fftShiftVector, ...
                obj.crossCorrelationVectors, obj.Gamma1, obj.Gamma2, ...
                obj.dcIsIncluded);
            %用varargout接收外部函数computeAllCostFunctions返回的值，他的参数是前期我们所准备的，具体怎么实现不谈（直接拿过来用）
            
            % ==========================================
            % 第三步：交卷
            % ==========================================
            % 如果导演组(调用这个函数的人)不仅想要分数，还想要对应的频率网格刻度，就一并打包退回去。
            if nargout == 2
            %如果调用的时候我想要两个返回量，我不仅要这个综合分数，还想要网格，那么就一起送给varargout
            % 只要分数 cost = obj.computeCostFunctions(x);
            % 既要分数，又要对应的频率值 [cost, pitchGrid] = obj.computeCostFunctions(x);
                varargout{2} = obj.fullPitchGrid;
            end
            
        end
        
        %核心大脑（贝叶斯终审与精确狙击）收信号 → 算代价 → 贝叶斯定阶 → 精细搜频 → 出最终 f0 结果。
        function varargout = estimate(obj, x, varargin)
                
            % 检查输入合法不合法，防呆检验
            if ~isvector(x) && length(x) == obj.N
                error(['First argument x must be vector of ' ...
                               'length N=', num2str(obj.N)]);
            elseif any(isnan(x))
                error(['There is at least one NaN in the data vector.']);
            end
            x = reshape(x, obj.N, 1); %竖着进来
            
            if length(varargin) == 1
                if isscalar(varargin{1})
                    obj.refinementTol = varargin{1};
                else
                    error('Argument 2 is not a scalar')
                end
            else
                obj.refinementTol = obj.defaultRefinementTol;
            end
            % if the data consists of all zeros then return zero model 
            % order
            
            % ==========================================
            % 第 0 步：选手防伪识别 (静音检测)
            % ==========================================
            % 如果传进来的录音根本没有声音 (能量 < 1e-14)，直接判定没人唱歌！
            % 防止评委对着纯静音的空气一通猛算。
            if x'*x < 1e-14
                estimatedPitch = nan; % 找不到音高
                estimatedOrder = 0;   % 伴唱数量（阶数）为0
            else 
                % ==========================================
                % 第 1 步：设定评委的“常理认知” (先验概率 Priors)
                % ==========================================
                % pitchLogPrior：假设候选基频在规定范围内出现的概率是均等的。
                % logModelPrior：假设这首歌带 0个、1个...一直到 L个 谐波次数的概率也是均等的。
                pitchLogPrior = -log(diff(obj.pitchBounds));
                %diff(obj.pitchBounds) = 你设定的音高搜索范围的总长度
                %这里假设：所有音高概率完全一样，均匀分布。均匀分布的概率密度 = 1 / 区间长度
                %取对数就是：log(1/长度) = -log(长度)
                %“我现在啥也不知道，就默认所有音高可能性都一样，先给每个音高记上一个固定的 log 概率。”
                logModelPrior = log(1/(obj.L+1));
                %“我也不知道声音有几个谐波，就默认 0～L 所有阶数可能性都一样，先给每个阶数记上一个固定 log 概率。”
                
                %简单来讲，我就是认为基频均匀分布，阶数也均匀分布，一切皆有可能
                
                
                % ==========================================
                % 第 2 步：审阅海选成绩 (计算对数似然 Likelihood)
                % ==========================================
                % 呼叫刚才说的“海选机器”，拿到基础分数矩阵 costs。
                costs = obj.computeCostFunctions(x);%拿到分数
               
                cod = costs*(1/(x'*x+obj.dataPowerRegParam));% 把分数做一个标准化处理（除以能量），得到 cod。
                
                [~, pitchLogLikelihood] = ...
                    computePitchLogLikelihood(cod, obj.N, obj.gPriorParam);
                % 结合评委自己的经验（gPriorParam），把分数转换成统计学上的“似然值”（有多像）。
                %~代表不想要的输出，直接扔掉！pitchLogLikelihood存的是每个候选基频对应的对数似然值
                %computePitchLogLikelihood(...)这是一个专门算 “基频可信度” 的函数，喂进去三样东西

                
                % ==========================================
                % 第 3 步：贝叶斯终审，绝杀“过拟合” (后验概率与模型定阶)
                % ==========================================
                % 这里是算法的灵魂！
                
                scaledPitchLogPosterior = ...
                    pitchLogLikelihood + pitchLogPrior;
                % 最终靠谱度 = 数据匹配得分 + 经验常识偏好
               
                logMarginalLikelihood = computeLogMarginalLikelihood(...
                    scaledPitchLogPosterior, obj.fullPitchGrid);
                 % 评委算出每个阶数的总体合理性（边缘似然）。
                
                obj.logPitchPdfs = scaledPitchLogPosterior-...
                    logMarginalLikelihood'*...
                    ones(1,size(scaledPitchLogPosterior,2));
                % 计算后验模型概率
                
                logMarginalLikelihood = [0, logMarginalLikelihood]; % 加上一个“0阶（没人唱歌纯噪音）”的情况，大家一起比拼。
                
                
                % 算出最终的“后验概率”（postModelPmf）。这就好像评委在综合打分：
                % “虽然带10个伴唱的模型得分最高，但考虑到模型太复杂的惩罚，实际上带3个伴唱才是最合理的解释！”
                % 用数据匹配度 + 经验偏好，算出每个谐波数的靠谱程度，选出最可能的模型阶数。
                postModelPmf = computePostModelPmf(...
                    logMarginalLikelihood, logModelPrior);  %logMarginalLikelihood（对数边缘似然）
                                                            %就是前面海选打分的结果：
                                                            %“数据看起来有多支持这个阶数模型”
                                                            %数值越大 = 这个谐波数（模型阶数）越匹配声音。
                                                            
                                                            %logModelPrior（对数模型先验）
                                                            %是我们人为预设的偏好：
                                                            %比如：更相信人声是少谐波、简单模型，不相信一上来就十几个谐波。
                                                            %相当于 “经验偏见”，防止模型乱选复杂阶数。
                                                            
                                                            %computePostModelPmf就是个外部函数
                                                            
                                                            % postModelPmf
                                                            %输出就是：
                                                            %模型阶数 1、2、…、L 各自的最终概率
                                                            %哪个概率最大，就选哪个作为最终的 estOrder。
                obj.logModelPmf = log(postModelPmf);

                % 一锤定音：选出概率最大的那个阶数！
                %在所有模型阶数的后验概率里，挑概率最大的那个，把它的位置转成真实阶数，就是最终估计的阶数。
                [~, estimatedOrderIdx] = max(postModelPmf);
                estimatedOrder = estimatedOrderIdx-1;      % postModelPmf 是一个概率数组：
                                                            %里面存的是：
                                                            %模型阶数 0 有多可信
                                                            %模型阶数 1 有多可信
                                                            %模型阶数 2 有多可信
                                                            %[~, estimatedOrderIdx] 只保留它在数组里的位置序号，不要最大值本身
                                                            %MATLAB 数组下标是从 1 开始的.但我们的模型阶数是从 0 开始（0 阶 = 噪声，无谐波）

                
                                                            
                % ==========================================
                % 第 4 步：放大镜极限微调 (黄金分割搜索精确定位)
                % ==========================================                                               
                if estimatedOrder > 0  % 如果确实有阶数
                    % 在最优模型阶数那一行找到分数最高的频率位置，再查表得到粗略的基频估计。
                    [~, pitchIndex] = ...
                        max(scaledPitchLogPosterior(estimatedOrder, :));%只看最佳谐波对应的那条曲线。并找到他的最大值 pitchIndex = 最高分对应的频率格子编号。
                    coarsePitchEstimate = obj.fullPitchGrid(pitchIndex(1));%用刚才找到的编号 pitchIndex(1) 去查表。得到粗略的基频估计值coarsePitchEstimate
                    
                    % 如果我们要求的精度比网格还要细
                    if obj.refinementTol < obj.defaultRefinementTol
                        % 以这个粗略音高为中心，左右各取一个小范围
                        pitchLimits = ...
                            coarsePitchEstimate+[-1/obj.F, 1/obj.F];% 精细搜索范围 = 粗估值 ± 一个粗网格间隔
                        
                        % 掏出放大镜：调用严格的原始 NLS 代价函数 (objFunction)
                        costFunction = @(f0) -objFunction(f0, x, ...
                            estimatedOrder, obj.dcIsIncluded, ...
                            obj.epsilon_ref);
                        
                        %@(f0)定义一个匿名函数，只有一个输入：→ 候选基频 f0
                        %objFunction(...)这是真正的匹配度计算函数,输出：拟合好坏 / 似然值
                        %objFunction = 这个 f0 像不像真实音高（分数越高越像）加负号 → 变成 “扣分”
                        %costFunction = 谁扣的分最少，谁就是最准的基频
                        
                        
                        % 使用【黄金分割搜索法】 (goldenSectionSearch) 在这个小范围里不断逼近，直到找到最极值的那个点！
                       %goldenSectionSearch：黄金分割搜索.一种经典的、不用求导、只靠不断缩小区间来找单峰函数最小值的高效算法。

                        [f0l, f0u] = goldenSectionSearch(costFunction, ...
                            pitchLimits(1), pitchLimits(2), ...
                            obj.refinementTol);
                        %f0l, f0u分别是最终区间的左边界和有边界
                        %黄金分割的算法输入:代价函数（越小越像）、
                        %精细搜索的上下限pitchLimits(1),pitchLimits(2）
                        %obj.refinementTol：精度要求（前面算过，为1/F）
                        
                        estimatedPitch = (f0l+f0u)/2; % 取边界的中间，精确狙击成功！
                    else
                        estimatedPitch = coarsePitchEstimate;%如果没有精细要求的话就直接粗频率
                    end
                else
                    estimatedPitch = nan;%如果没有人唱歌（阶数）就空
                end
            end
            % 保存结果
            obj.estPitch = estimatedPitch;
            obj.estOrder = estimatedOrder;
            
            if nargout >= 1
                varargout{1} = estimatedPitch;  %如果我只要一个结果的话，比如代码写成 pitch = estimator.estimate(x)就只给基频
            end
            
            if nargout >= 2
                varargout{2} = estimatedOrder;  %如果我要两个结果，比如写成 [pitch, order] = estimator.estimate(x)就给基频和阶数
            end
            if nargout >= 3
                [~, alpha] = objFunction(estimatedPitch, x, ...
                    estimatedOrder, obj.dcIsIncluded);  %如果我要三个结果，就给他基频、阶数和音量。这个音量调用objFunction现场算，存到alpha里面
                varargout{3} = alpha;
            end
            
        end
    end
end
