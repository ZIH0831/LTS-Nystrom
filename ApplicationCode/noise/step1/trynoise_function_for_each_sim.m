function [] = trynoise_function_for_each_sim(trnwin, iSim, stdize,index)

sStart = tic;
nSim = 1; % total number of simulations run in this function

%**************************************************************************
% Choices
%**************************************************************************               
sampling_method = 'uniform'; % Sampling method.
gamma = 2;                     % Gamma parameter used in result names.
log_lamlist    = [-6:1:3];           % Log10 regularization grid.
lamlist         = 10.^(log_lamlist);
lamlist         = [0,lamlist];
saveon = 1;
demean = 0;
maxP = 12000;
% Candidate feature dimensions.
Plist   = [3000,4000,5000];

nL              = length(lamlist);
nP              = length(Plist);


% Build the output filename.
para_str = strcat(sampling_method,'-trnwin-' ,num2str(trnwin),'-maxP-', num2str(maxP), '-gamma-', num2str(gamma), '-stdize-', num2str(stdize), '-demean-', num2str(demean));

%**************************************************************************
% Save path
%**************************************************************************


para_str2 = strcat('./trynoise_SeparateSims','/',index,'/');
save_path = strcat(para_str2, para_str);
mkdir(save_path);

%**************************************************************************
% Load Data
%**************************************************************************
s = iSim;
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
    
    % Number of observations in X.
    n_samples = size(X, 1);  % Number of rows in X.
    X_feautres = size(X, 2);
    % Number of noise variables to add.
    n_noises = maxP-X_feautres;
    rng(s);
    % Generate the noise matrix.
    noise = randn(n_samples, n_noises);  % Draw independent standard normal noise.
    
    % Append noise variables to the original predictors.
    X = [X, noise];  % Concatenate columns.


end

T       = length(Y);

%**************************************************************************
% Output Space
%**************************************************************************

Yprd    = nan(T,nP,nL,nSim);
Bnrm    = nan(T,nP,nL,nSim);


disp(s);
disp(nP);


%**************************************************************************
% Estimation
%**************************************************************************

for t = trnwin+1:T         % Rolling-window estimation.
    disp(t);
    trnloc  = (t-trnwin):t-1;
    X_train_all = X(trnloc, :);  % Training observations.
    X_test_all  = X(t, :);        % Test observation.
    Y_train = Y(trnloc);
    

    Yprdtmp     = nan(nP,nL);
    Bnrmtmp     = nan(nP,nL);
    % Loop over candidate feature dimensions.
    for p = 1:nP
        P = floor(Plist(p));
   
        X_train = X_train_all(:, 1:P);
        X_test = X_test_all(:, 1:P);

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

        B = get_beta(Y_train, X_train, lamlist);
        
        Yprdtmp(p,:)= X_test * B + Ymn;
        Bnrmtmp(p,:) = sum(B.^2);
    end

    Yprd(t,:,:,1)   = Yprdtmp;
    Bnrm(t,:,:,1)   = Bnrmtmp;
end

% Report elapsed time.
elapsed_time = toc(sStart);  
fprintf('Simulation %d completed in %.2f seconds.\n', iSim, elapsed_time);


if saveon == 1    
    if iSim == 1
        save([save_path '/iSim' num2str(iSim) '.mat']);
    else 
        save([save_path '/iSim' num2str(iSim) '.mat'], 'Yprd', 'Bnrm');
    end
end


end
