function [] = rffexhibits_function(gamma, trnwin, stdize,M,nSim,index)
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% The function generates exhibits in empirical analysis
% Parameters:
% gamma: gamma in Random Fourier Features
% trnwin: training window
% stdize: Standardization. stdize = 1 means True
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

tic

%**************************************************************************
% Choices of parameters
%**************************************************************************
% Demeaning = False
demean      = 0;

maxP             = 12000;             % Maximum feature dimension.


% saving string
para_str = strcat('maxP-', num2str(maxP),'-trnwin-',num2str(trnwin), '-gamma-', num2str(gamma), '-stdize-', num2str(stdize), '-demean-', num2str(demean));


% Local path
datadir     = strcat ('../step1/tryrff_SeparateSims_',num2str(gamma),'/',index,'/' );
save_path = strcat(datadir, para_str);
combined_data_save_path = strcat('./combined_data_M',num2str(M),'_',num2str(gamma),'/',index,'/');

% build the output folders
mkdir(combined_data_save_path);

%**************************************************************************
% Load parameters and benchmark
%**************************************************************************
filename = strcat([save_path '/iSim1.mat']);
load(filename, 'T','nP','nL','Y' ,'Plist', 'log_lamlist');

Yprd_collect    = nan(T,nP,nL,nSim); % predicted Y
Bnrm_collect    = nan(T,nP,nL,nSim); % beta norm

%**************************************************************************
% Collect simulation results
%**************************************************************************


for s = 1:nSim
    disp(s); % random seed
    % load data
    filename = strcat([save_path '/' 'iSim' num2str(s) '.mat']);
    load(filename, 'Yprd', 'Bnrm');
    
    Yprd_collect(:,:,:,s)   = Yprd;
    Bnrm_collect(:,:,:,s)   = Bnrm;
end

clearvars Yprd Bnrm
Yprd = Yprd_collect;
Bnrm = Bnrm_collect;

Bnrmbar     = nanmean(Bnrm,4);
Bnrmbar     = squeeze(nanmean(Bnrmbar,1));
timing      = Yprd.*Y';
pihat       = [squeeze(nanmean(Yprd(:,nP,nL,:),4)) squeeze(nanmean(Yprd(:,1,1,:),4))];

disp('Data Loaded')
toc

% percentile list
pctlist     = [1 2.5 5 25 50 75 95 97.5 99];

%% Generate exhibits
%**************************************************************************
% Portfolio Evaluation: Full Sample
%**************************************************************************

subbeg      = 1930;
subend      = 2020;

nPct        = length(pctlist);

% Suffix
suffix      = ['M',num2str(M),'-','rff','-trnwin-',num2str(trnwin),'-maxP-', num2str(maxP), '-gamma-', num2str(gamma), '-stdize-', num2str(stdize), '-demean-', num2str(demean) '-' num2str(subbeg) '-' num2str(subend)];
performance_filename = strcat(combined_data_save_path, suffix, '.mat');

% generate performance measurements
if isfile(performance_filename)
    load(performance_filename);
else

    %**************************************************************************
    % Performance initialization
    %**************************************************************************
    if M==1
        ER          = nan(nP,nL);
        SR          = nan(nP,nL);
        vol         = nan(nP,nL);
        IR          = nan(nP,nL);
        IRt         = nan(nP,nL);
        alpha       = nan(nP,nL);
        R2          = nan(nP,nL);
        IRstd       = nan(nP,nL);
        MSE         = nan(nP,nL);
        
        ERpct       = nan(nP,nL,nPct);
        SRpct       = nan(nP,nL,nPct);
        volpct      = nan(nP,nL,nPct);
        IRpct       = nan(nP,nL,nPct);
        IRtpct      = nan(nP,nL,nPct);
        alphapct    = nan(nP,nL,nPct);
        R2pct       = nan(nP,nL,nPct);
        MSEpct      = nan(nP,nL,nPct);
        Ytmp        = Y';
        for p=1:nP
            for l=1:nL
                ERtmp           = nan(nSim,1);
                voltmp          = nan(nSim,1);
                IRtmp           = nan(nSim,1);
                IRttmp          = nan(nSim,1);
                alphatmp        = nan(nSim,1);
                R2tmp           = nan(nSim,1);
                IRstdtmp        = nan(nSim,1);
                MSEtmp          = nan(nSim,1);
                timtmp          = squeeze(timing(:,p,l,:));
                Yprdtmp         = squeeze(Yprd(:,p,l,:));
        
                for i=1:nSim
                    stats       = regstats(timtmp(:,i),Ytmp,'linear',{'tstat','r'});
                    SRtmp(i)    = sharpe(timtmp(:,i));
                    ERtmp(i)    = nanmean(timtmp(:,i));
                    voltmp(i)   = nanstd(timtmp(:,i));
                    IRtmp(i)    = stats.tstat.beta(1)/nanstd(stats.r);
                    IRttmp(i)   = stats.tstat.t(1);
                    alphatmp(i) = stats.tstat.beta(1);
                    IRstdtmp(i) = nanstd(stats.r);
        
                    loc     = find(~isnan(Yprdtmp(:,i)+Ytmp));
                    R2tmp(i)    = 1-var(Yprdtmp(loc,i)-Ytmp(loc),'omitnan')/var(Ytmp(loc),'omitnan');
        
                    MSEtmp(i) = mean((Yprdtmp(loc, i) - Ytmp(loc)).^2, 'omitnan');
                end
                SR(p,l)         = nanmean(SRtmp);
                ER(p,l)         = nanmean(ERtmp);
                vol(p,l)        = nanmean(voltmp);
                IR(p,l)         = nanmean(IRtmp);
                IRt(p,l)        = nanmean(IRttmp);
                alpha(p,l)      = nanmean(alphatmp);
                R2(p,l)         = nanmean(R2tmp);
                IRstd(p,l)      = nanmean(IRstdtmp);
                MSE(p,l)        = nanmean(MSEtmp); 
        
                SRpct(p,l,:)    = prctile(SRtmp,pctlist);
                ERpct(p,l,:)    = prctile(ERtmp,pctlist);
                volpct(p,l,:)   = prctile(voltmp,pctlist);
                IRpct(p,l,:)    = prctile(IRtmp,pctlist);
                IRtpct(p,l,:)   = prctile(IRttmp,pctlist);
                alphapct(p,l,:) = prctile(alphatmp,pctlist);
                R2pct(p,l,:)    = prctile(R2tmp,pctlist);  
                MSEpct(p,l,:)   = prctile(MSEtmp, pctlist);
                disp(['p=' num2str(p) ', l=' num2str(l)])
            end
        end
    else


    %**************************************************************************
    % Performance initialization
    % **************************************************************************
        ER          = nan(nP,nL);
        SR          = nan(nP,nL);
        vol         = nan(nP,nL);
        IR          = nan(nP,nL);
        IRt         = nan(nP,nL);
        alpha       = nan(nP,nL);
        R2          = nan(nP,nL);
        IRstd       = nan(nP,nL);
        MSE         = nan(nP,nL);

        ERpct       = nan(nP,nL,nPct);
        SRpct       = nan(nP,nL,nPct);
        volpct      = nan(nP,nL,nPct);
        IRpct       = nan(nP,nL,nPct);
        IRtpct      = nan(nP,nL,nPct);
        alphapct    = nan(nP,nL,nPct);
        R2pct       = nan(nP,nL,nPct);
        MSEpct      = nan(nP,nL,nPct);
        Ytmp        = Y';

        for p=1:nP
            for l=1:nL
%                 Extract the timing data for all simulations
                timtmp = squeeze(timing(:,p,l,:));  % This is nSim x time_series_length

%                 Calculate the mean timing sequence across all simulations
                tim_mean = nanmean(timtmp, 2);  % Take mean across simulations, now it's a single time series

%                 Initialize temporary storage for indicators based on the mean timing
                Yprdtmp         = squeeze(Yprd(:,p,l,:));
                Yprdtmp_mean    = nanmean(Yprdtmp, 2);

%                 Calculate statistics based on the mean timing
                stats = regstats(tim_mean, Ytmp, 'linear', {'tstat','r'});
                SRtmp   = sharpe(tim_mean);  % Calculate sharpe ratio on mean timing
                ERtmp   = nanmean(tim_mean);  % Calculate mean excess return
                voltmp  = nanstd(tim_mean);  % Calculate volatility (standard deviation)
                IRtmp   = stats.tstat.beta(1) / nanstd(stats.r);  % Information ratio
                IRttmp  = stats.tstat.t(1);  % t-statistic for the intercept (alpha)
                alphatmp = stats.tstat.beta(1);  % alpha (intercept of regression)
                IRstdtmp = nanstd(stats.r);  % Standard deviation of residuals

%                 Calculate R2 based on the predicted values and actual values
                loc = find(~isnan(Yprdtmp_mean + Ytmp));  % Find non-NaN indices
                R2tmp = 1 - var(Yprdtmp_mean(loc) - Ytmp(loc), 'omitnan') / var(Ytmp(loc), 'omitnan');

 % Calculate MSE.
                MSEtmp = mean((Yprdtmp_mean(loc) - Ytmp(loc)).^2, 'omitnan'); 

%                 Store the calculated metrics for this p and l combination
                SR(p,l)         = SRtmp;
                ER(p,l)         = ERtmp;
                vol(p,l)        = voltmp;
                IR(p,l)         = IRtmp;
                IRt(p,l)        = IRttmp;
                alpha(p,l)      = alphatmp;
                R2(p,l)         = R2tmp;
                IRstd(p,l)      = IRstdtmp;
                MSE(p,l)        = MSEtmp;  % Store MSE.

%                 For the percentile calculation, since we're using the mean, there's no need for multiple percentiles
%                 You could calculate the percentiles if needed, but it's not meaningful for a single value
                SRpct(p,l,:)    = prctile(SRtmp, pctlist);
                ERpct(p,l,:)    = prctile(ERtmp, pctlist);
                volpct(p,l,:)   = prctile(voltmp, pctlist);
                IRpct(p,l,:)    = prctile(IRtmp, pctlist);
                IRtpct(p,l,:)   = prctile(IRttmp, pctlist);
                alphapct(p,l,:) = prctile(alphatmp, pctlist);
                R2pct(p,l,:)    = prctile(R2tmp, pctlist);
                MSEpct(p,l,:)   = prctile(MSEtmp, pctlist);  % Store MSE percentiles.

                disp(['p=' num2str(p) ', l=' num2str(l)])
            end
        end  
    end
    % save the data
    SR_sqrt = SR*sqrt(12) ;
    save(performance_filename,'log_lamlist','Plist','ER','SR', 'SR_sqrt', 'vol','IR','IRt','alpha','R2','MSE',...
        'ERpct','SRpct', 'volpct','IRpct','IRtpct','alphapct','R2pct', 'IRstd','MSEpct',...
        'Bnrmbar','timing', 'pihat', 'Yprd', '-v7.3')
end

end