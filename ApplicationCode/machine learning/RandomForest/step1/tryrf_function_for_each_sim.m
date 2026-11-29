function [] = tryrf_function_for_each_sim(trnwin, iSim, stdize,index)

sStart = tic;
nSim = 1; % total number of simulations run in this function

%**************************************************************************
% Choices
%**************************************************************************
nTree = 500;
min_leaf_divisors = [36,24,12];
predictor_rule = "all";
inBagFraction = 0.75;
sampleWithReplacement = false;
sampleWithReplacementOptions = {'off','on'};
saveon = 1;
demean = 0;

minLeaf_list = unique(max(1,round(trnwin ./ min_leaf_divisors)),'stable');
if numel(minLeaf_list) ~= 3
    error('The RF configuration must produce exactly three distinct MinLeafSize candidates.');
end
param_candidates = struct('nTree', {}, 'minLeafRatio', {}, 'minLeaf', {}, ...
    'predictorRule', {}, 'nPredSample', {}, 'inBagFraction', {}, ...
    'sampleWithReplacement', {});
for iLeaf = 1:numel(minLeaf_list)
    param_candidates(iLeaf).nTree = nTree;
    param_candidates(iLeaf).minLeafRatio = 1/min_leaf_divisors(iLeaf);
    param_candidates(iLeaf).minLeaf = minLeaf_list(iLeaf);
    param_candidates(iLeaf).predictorRule = predictor_rule;
    param_candidates(iLeaf).nPredSample = NaN;
    param_candidates(iLeaf).inBagFraction = inBagFraction;
    param_candidates(iLeaf).sampleWithReplacement = sampleWithReplacement;
end
nP_candidates = numel(param_candidates);
nP = nP_candidates;
nL = 1;

% Build the output filename.
para_str = strcat('trnwin-' ,num2str(trnwin), '-stdize-', num2str(stdize), '-demean-', num2str(demean));

%**************************************************************************
% Save path
%**************************************************************************

para_str2 = strcat('./trymoremethod_SeparateSims','/',index,'/');
save_path = strcat(para_str2, para_str);
mkdir(save_path);

%**************************************************************************
% Load Data
%**************************************************************************

data =strcat( '../../../getdata/',index,'_data.mat');
load (data,'X','Y','dates'); 

X       = [X lagmatrix(Y,[1])];

if stdize == 1
    X       = volstdbwd(X,[]);

    Y2      = 0;
    for j=1:12
        Y2  = Y2+lagmatrix(Y.^2,[j]);
    end
    Y2      = Y2/12;
    Y       = Y./sqrt(Y2);
    clear Y2

    Y       = Y(37:end);
    X       = X(37:end,:);
    dates   = dates(37:end,:);
end

T       = length(Y);

% Resolve "all" after loading the current index because the number of
% available predictors can differ across indices.
nPredSample = size(X,2);
for iLeaf = 1:nP_candidates
    param_candidates(iLeaf).nPredSample = nPredSample;
end
param_list = param_candidates;
param_labels = arrayfun(@(p) jsonencode(param_candidates(p)),1:nP, ...
    'UniformOutput',false);

%**************************************************************************
% Output Space
%**************************************************************************

Yprd    = nan(T,nP,nL,nSim);

s = iSim; % Random seed for this simulation.

rng(s)
%**************************************************************************
% Estimation
%**************************************************************************
for t = trnwin+1:T         % Rolling-window estimation.
    disp(t);
    trnloc  = (t-trnwin):t-1;
    X_train = X(trnloc, :);  % Training observations.
    X_test  = X(t, :);        % Test observation.
    Y_train = Y(trnloc);

    if demean == 1
        Ymn     = nanmean(Y_train);
        Xmn     = nanmean(X_train,1);
    else
        Ymn     = 0;
        Xmn     = 0;
    end           
    Y_train     = Y_train-Ymn;
    X_train     = X_train-Xmn;
    X_test      = X_test-Xmn;
    Xstd        = nanstd(X_train,[],1);
    X_train     = X_train./Xstd;
    X_test      = X_test./Xstd;
    
    Yprdtmp = nan(nP_candidates,1);
    for p = 1:nP_candidates
        rng(s);
        Mdl=TreeBagger(param_candidates(p).nTree,X_train, Y_train, ...
            'Method','regression', ...
            'NumPredictorsToSample',param_candidates(p).nPredSample, ...
            'MinLeafSize',param_candidates(p).minLeaf, ...
            'InBagFraction',param_candidates(p).inBagFraction, ...
            'SampleWithReplacement', ...
            sampleWithReplacementOptions{1+param_candidates(p).sampleWithReplacement});
                
        [Yprdtmp_1, ~] = predict(Mdl, X_test);
        Yprdtmp(p) = Yprdtmp_1;
    end
    Yprd(t,:,1,1) = reshape(Yprdtmp,[1,nP]);
end



% Report elapsed time.
elapsed_time = toc(sStart);  
fprintf('Simulation %d completed in %.2f seconds.\n', iSim, elapsed_time);


if saveon == 1    
    if iSim == 1
        save([save_path '/iSim' num2str(iSim) '.mat'], 'Yprd','nP','nL','param_list','param_labels','T','Y','dates','trnwin','stdize','demean');
    else 
        save([save_path '/iSim' num2str(iSim) '.mat'], 'Yprd','nP','nL','param_list','param_labels');
    end
end

end
