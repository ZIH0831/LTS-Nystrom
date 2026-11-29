clear
% To get Y, X_est and Cov
data = cell(100,4);
for j = 1:100
    j
    i = num2str(j);
    ddd=eval(['xlsread("firm',i,'")']);
    %ddd=eval(['xlsread("weeklyfirm',i,'")']);
    Y = ddd(:,1);
    M  = ddd(:,2);
    %lev; mb; size; eps; VIX stls chm3rate chy10m3 chbaay10
    U = ddd(:,3:11);
    [data{j,1},data{j,2},data{j,3},data{j,4}] = em_bothsigma(Y,M,U);
end
save DataAndCov_ar1garch11_daily