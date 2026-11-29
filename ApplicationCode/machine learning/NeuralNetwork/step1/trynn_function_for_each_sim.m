function [] = trynn_function_for_each_sim(trnwin, iSim, stdize,index)

nSim = 1; % total number of simulations run in this function

%**************************************************************************
% Choices
%**************************************************************************

saveon = 1;
demean = 0;

hidden_layer_candidates ={[16,8,4],[8,4],[4]};
first_epochs = 1000;
update_epochs = 50;
mu = 0.001;
max_fail = 8;
regularization = 0;
goal = 1e-8;

if numel(hidden_layer_candidates) ~= 3
    error('The NN configuration must contain exactly three candidate structures.');
end

param_candidates = struct('hidden_layers', {}, 'optimizer', {}, ...
    'first_epochs', {}, 'update_epochs', {}, 'mu', {}, ...
    'max_fail', {}, 'regularization', {}, 'goal', {});
for iLayer = 1:numel(hidden_layer_candidates)
    param_candidates(iLayer).hidden_layers = hidden_layer_candidates{iLayer};
    param_candidates(iLayer).optimizer = 'trainlm';
    param_candidates(iLayer).first_epochs = first_epochs;
    param_candidates(iLayer).update_epochs = update_epochs;
    param_candidates(iLayer).mu = mu;
    param_candidates(iLayer).max_fail = max_fail;
    param_candidates(iLayer).regularization = regularization;
    param_candidates(iLayer).goal = goal;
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
        Y2  = Y2 + lagmatrix(Y.^2,[j]);
    end
    Y2      = Y2 / 12;
    Y       = Y ./ sqrt(Y2);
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
% Estimation: Fixed Train Window Version
%**************************************************************************
net_list = cell(nP_candidates,1);
for t = trnwin+1:T         % Rolling-window estimation.
    disp(t);
    trnloc  = (t-trnwin):t-1;
    X_train = X(trnloc, :);  % Training observations.
    Y_train = Y(trnloc);
    X_test  = X(t, :);        % Test observation.

    % Demean and standardize.
    if demean == 1
        Ymn = nanmean(Y_train);
        Xmn = nanmean(X_train,1);
    else
        Ymn = 0;
        Xmn = 0;
    end
    
    Y_train = Y_train - Ymn;
    X_train = X_train - Xmn;
    X_test  = X_test  - Xmn;
    
    Xstd = nanstd(X_train, [], 1);
    X_train = X_train ./ Xstd;
    X_test  = X_test  ./ Xstd;

    rng(s)
    Yprdtmp = nan(nP_candidates,1);
    for p = 1:nP_candidates
        rng(s)
        net = net_list{p};
        % Train longer initially, then update the fitted network.
        if isempty(net)
            net = feedforwardnet(param_candidates(p).hidden_layers);
            net.trainFcn = 'trainlm';
            net.trainParam.epochs = param_candidates(p).first_epochs;
            net.trainParam.showWindow = false;
            net.trainParam.showCommandLine = false;
        else
            net.trainParam.epochs = param_candidates(p).update_epochs;
        end
        net.trainParam.mu = param_candidates(p).mu;
        net.trainParam.max_fail = param_candidates(p).max_fail;
        net.trainParam.goal = param_candidates(p).goal;
        net.performParam.regularization = ...
            param_candidates(p).regularization;
        net = train(net,X_train',Y_train');
        net_list{p} = net;
    
        % Generate predictions.
        Yprdtmp(p) = net(X_test');
    end
    Yprd(t,:,1,1) = reshape(Yprdtmp,[1,nP]);
end


if saveon == 1    
    if iSim == 1
        save([save_path '/iSim' num2str(iSim) '.mat'], 'Yprd','nP','nL','param_list','param_labels','T','Y','dates','trnwin','stdize','demean');
    else 
        save([save_path '/iSim' num2str(iSim) '.mat'], 'Yprd','nP','nL','param_list','param_labels');
    end
end

end
