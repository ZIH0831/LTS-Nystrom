function [] = tryxgboost_function_for_each_sim(trnwin, iSim, stdize,index)

sStart = tic;
nSim = 1; % total number of simulations run in this function

%**************************************************************************
% Choices
%**************************************************************************
saveon = 1;
demean = 0;

n_estimators = 500;
learning_rate = 0.05;
depth_list = [2,4,6];

if numel(depth_list) ~= 3 || numel(unique(depth_list)) ~= 3
    error('The XGBoost configuration must contain exactly three distinct depths.');
end

param_candidates = struct('iterations', {}, 'learning_rate', {}, 'depth', {});
for iDepth = 1:numel(depth_list)
    param_candidates(iDepth).iterations = n_estimators;
    param_candidates(iDepth).learning_rate = learning_rate;
    param_candidates(iDepth).depth = depth_list(iDepth);
end
nP_candidates = numel(param_candidates);
nP = nP_candidates;
nL = 1;
param_list = param_candidates;
param_labels = arrayfun(@(p) jsonencode(param_candidates(p)),1:nP, ...
    'UniformOutput',false);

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

    % Check the Python environment.
    pyenv;
    
    % Import Python modules.
    np       = py.importlib.import_module('numpy');
    xgb = py.importlib.import_module('xgboost');
    
    % Reshape the response to a row vector before conversion to Python.
    Y_train = Y_train(:).';  
    Y_train_py = np.array(Y_train, pyargs('ndmin', int32(1)));
    Y_train_py = Y_train_py.squeeze();
    
    % Keep predictors as an N-by-d matrix with two dimensions.
    X_train_py = np.array(X_train,pyargs('ndmin', int32(2)));
    X_test_py  = np.array(X_test, pyargs('ndmin', int32(2)));
    
    Yprdtmp_all = nan(nP_candidates,1);
    for p = 1:nP_candidates
        % Create and fit the model.
        model = xgb.XGBRegressor(pyargs( ...
            'n_estimators',  int32(param_candidates(p).iterations), ...
            'learning_rate', param_candidates(p).learning_rate, ...
            'max_depth',     int32(param_candidates(p).depth), ...
            'n_jobs',        int32(1), ...
            'verbosity',     int32(0) ...
        ));
        
        model.fit(X_train_py, Y_train_py);
        
        % Predict and convert the results to MATLAB.
        Y_pred_py = model.predict(X_test_py);
        Yprdtmp    = double(Y_pred_py);
        
        Yprdtmp_all(p) = Yprdtmp;
    end
    Yprd(t,:,1,1) = reshape(Yprdtmp_all,[1,nP]);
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
