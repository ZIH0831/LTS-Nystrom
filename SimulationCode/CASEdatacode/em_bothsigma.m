function [Y_2use, X_est, Cov_boot, beta_boot] = em_bothsigma(Y,M,U)
% X or beta = [cons, h, {four financial, sigma, sigmaM, five macro}, {variables*h}]
% VarMd = gjr('GARCHLags',1,'ARCHLags',1,'LeverageLags',1,'distribution','t');

% Md = gjr('GARCHLags',1,'ARCHLags',1,'LeverageLags',1,'distribution','t');
% StockMd = gjr('GARCHLags',1,'ARCHLags',1,'LeverageLags',1,'distribution','t');

% Md = garch('GARCHLags',1,'ARCHLags',1,'Distribution','t');
% StockMd = garch('GARCHLags',1,'ARCHLags',1,'Distribution','t');

% VarMd = gjr('GARCHLags',1,'ARCHLags',1,'LeverageLags',1,'distribution','t');
VarMd   = garch('GARCHLags',1,'ARCHLags',1,'Distribution','t');
Md      = arima('ARLags',1,'Variance',VarMd);
StockMd = arima('ARLags',1,'Variance',VarMd);
alpha_h=0.05;
    options = optimoptions(@fmincon,'Algorithm','interior-point');
    EstMd = estimate(Md,M,'display','off','options',options);
    % EstMd = estimate(Md,M,'display','off');

    % 1. including ar(1)
    [res,conv] = infer(EstMd,M);
    sigma_est_market = sqrt(conv); % std is the conditional standard deviations;
    epsM_est = res./sigma_est_market;
    % 2. not including ar(1)
    % [conv] = infer(EstMd,M);
    % epsM_est = M./sigma_est_market; % inn is the innovation terms, which are the residuals divided by std.

h_est = double(epsM_est<sqrt((EstMd.Distribution.DoF-2)/EstMd.Distribution.DoF)*tinv(alpha_h,EstMd.Distribution.DoF));
h_est_2use = h_est(2:end);
%%%%%%%
sigma_est_2use_market = sigma_est_market(2:end);
sigma_demean_market = sigma_est_2use_market - mean(sigma_est_2use_market);

U_2use = U(2:end,:);
U_demean = U_2use-mean(U_2use);
U_firm = U_demean(:,1:4);
U_macro= U_demean(:,5:9);

    EstStockMd = estimate(StockMd,Y,'display','off','options',options);
%     EstStockMd = estimate(StockMd,Y,'display','off');
[~,conv_stock] = infer(EstStockMd,Y);
% [conv_stock] = infer(EstStockMd,Y);
sigma_stock = sqrt(conv_stock);
sigma_2use = sigma_stock(2:end);
sigma_demean = sigma_2use - mean(sigma_2use);

allcontrol = [U_firm, sigma_demean, sigma_demean_market, U_macro];
% allcontrol = [sigma_demean_market, U_demean];
X_est = [ones(length(h_est_2use),1),    h_est_2use,    allcontrol,    h_est_2use.*allcontrol];

Y_2use = Y(2:end);
beta = ((X_est'*X_est)\(X_est'*Y_2use))';

bootstrap_num = 1000;
[~,K]=size(X_est);
beta_boot=nan(bootstrap_num,K);
parfor boot = 1:bootstrap_num-1
%for boot=14
    rng(boot);
    %%% Stationary Bootstrap
    [id,~]=scboot(Y);
    M_boot = M(id);
    Y_boot = Y(id);
    U_boot = U(id,:);
        EstMd_boot = estimate(Md,M_boot,'display','off','options',options);
    %     EstMd_boot = estimate(Md,M_boot,'display','off');
    
        % 1. including ar(1)
        [res_boot,conv_boot] = infer(EstMd_boot,M_boot);
        sigma_boot_market = sqrt(conv_boot);
        epsM_boot = res_boot./sigma_boot_market;
        % 2. not including ar(1)
    %     [conv_boot] = infer(EstMd_boot,M_boot);
    %     epsM_boot = M_boot./sigma_boot_market;

    h_boot = double(epsM_boot<sqrt((EstMd_boot.Distribution.DoF-2)/EstMd_boot.Distribution.DoF)*tinv(alpha_h,EstMd_boot.Distribution.DoF));
    
    sigma_boot_2use_market = sigma_boot_market(2:end);
    sigma_boot_demean_market = sigma_boot_2use_market - mean(sigma_boot_2use_market);
    
    h_boot_2use = h_boot(2:end);
    U_boot_2use = U_boot(2:end,:);
    
    U_boot_demean = U_boot_2use - mean(U_boot_2use);
    U_firm_boot = U_boot_demean(:,1:4);
    U_macro_boot= U_boot_demean(:,5:9);
%     
        EstStockMd_boot = estimate(StockMd,Y_boot,'display','off','options',options);
%         EstStockMd_boot = estimate(StockMd,Y_boot,'display','off');
    
    [~,conv_stock] = infer(EstStockMd_boot,Y_boot);
%     [conv_stock] = infer(EstStockMd_boot,Y_boot);
    sigma_stock = sqrt(conv_stock);
    sigma_2use = sigma_stock(2:end);
    sigma_boot_demean = sigma_2use - mean(sigma_2use);
%     
    allcontrol = [U_firm_boot, sigma_boot_demean, sigma_boot_demean_market, U_macro_boot];
%     allcontrol = [sigma_boot_demean_market, U_boot_demean];
    X_boot = [ones(length(h_boot_2use),1),    h_boot_2use,    allcontrol,    h_boot_2use.*allcontrol];
    Y_boot_2use = Y_boot(2:end);
    beta_boot(boot,:) = ((X_boot'*X_boot)\(X_boot'*Y_boot_2use))';
 end
beta_boot(end,:)=beta;
Cov_boot = cov(beta_boot);
%yy{mm}=Y; xx{mm}=X_est;cc{mm}=Cov_boot;bb{mm}=beta_boot; bbf{mm}=beta_boot_filter; xxb{mm}=X_boot; yyb{mm}=Y_boot; hh{mm}= h_est;
end

