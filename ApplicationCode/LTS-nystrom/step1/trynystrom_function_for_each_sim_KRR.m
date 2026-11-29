function [] = trynystrom_function_for_each_sim_KRR(trnwin,iSim, stdize,kernel,sampling_method,index,Time_sampling_stride)

sStart = tic;
nSim = 1; % total number of simulations run in this function

%**************************************************************************
% Choices
%**************************************************************************   
numgamma = 7;

log_lamlist    = [-6:1:3];           % Regularization grid.
lamlist         = 10.^(log_lamlist);
lamlist         = [0,lamlist];

saveon = 1;
demean = 0;

if trnwin == 60
    Plist = [2:1:5,10:5:60];
elseif trnwin == 120
    Plist = [2,5,8,10:10:120];
end

P_max = floor((trnwin - 1) / Time_sampling_stride) + 1;

% Restrict the landmark grid to feasible sizes.
Plist = Plist(Plist <= P_max);

nL              = length(lamlist);
nP              = length(Plist);


% Build the output path suffix.
para_str = strcat(sampling_method,'-',kernel,'-trnwin-' ,num2str(trnwin), '-gamma-', num2str(numgamma), '-stdize-', num2str(stdize), '-demean-', num2str(demean),'-stride-', num2str(Time_sampling_stride));

%**************************************************************************
% Save path
%**************************************************************************

para_str2 = strcat('./trynystrom_SeparateSims_', num2str(numgamma),'/',index,'/');
save_path = strcat(para_str2, para_str);
% Check whether the output directory already exists.
if ~exist(save_path, 'dir')
    mkdir(save_path); % Create the output directory.
else
    disp(['Directory already exists: ', save_path]);
    return; % Skip a specification that has already been created.
end
%**************************************************************************
% Load Data
%**************************************************************************
data =strcat( '../../getdata/',index,'_data.mat');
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


%**************************************************************************
% Estimation
%**************************************************************************

for t = trnwin+1:T         % Rolling-window estimation.
    disp(t);
        
    Yprdtmp     = nan(nP,nL);
    % Iterate over the landmark sizes.
    for p = 1:nP
        P = floor(Plist(p));

        trnloc  = (t-trnwin):t-1;
        X_train = X(trnloc, :);  % Training sample.
        X_test  = X(t, :);        % Test observation.
        Y_train = Y(trnloc);

        selected_indices = time_series_sampling_adaptive_new_global(X_train, P, Time_sampling_stride);

        % Select the landmarks from the training sample.
        X_sample = X_train(selected_indices, :);
        data_m = X_sample;
        %% Compute K(x,x') on training set  
        Knm =  KernelMetric(X_train, data_m, kernel);
        Kmm =  KernelMetric(data_m, data_m,kernel);
        %% Compute K(x, x') on training and testing set
        Ktetr = KernelMetric(X_test,data_m,kernel);

        %% Compute Y_test
        N = size(X_train,1);
        lambda =  lamlist * trnwin;
        L       = length(lambda);
        for l=1:L
            Yprdtmp(p,l) = Ktetr*(pinv(Knm'*Knm + lambda(l)*Kmm*N)*Knm'*Y_train);
        end
    Yprd(t,:,:,1)   = Yprdtmp;
    end
end

% Report elapsed time.
elapsed_time = toc(sStart);  
fprintf('Simulation %d completed in %.2f seconds.\n', iSim, elapsed_time);


if saveon == 1    
    if iSim == 1
        save([save_path '/iSim' num2str(iSim) '.mat']);
    else 
        save([save_path '/iSim' num2str(iSim) '.mat'], 'Yprd');
    end
end


end

