% To do the test using the Y X_est and Cov_boot
% There are 3 groups of test. 
%   First, h and firm characteristic, including financial variable and
%   sigma (1*h+4*f+1*sigma);
%   Second, macro factors, including market sigma and others
%   Third, the joint test
clear
zcon = zeros(1,24);
Sec_con =zcon; Sec_con(2)=1;
%% First group
RRrr1 = cell(6,2);
Rhit =zcon; Rhit(2)=1; RRrr1{1,1}=Rhit; RRrr1{1,2}=0;
for i = 2:6
    RF = zcon; RF(i+12)=1; RRrr1{i,1}=RF; RRrr1{i,2}=0;
end
%% Second Group
RRrr2 = cell(6,2);
for i = 1:6
    RM = zcon; RM(i+18)=1; RRrr2{i,1}=RM; RRrr2{i,2}=0;
end
%% Third Group
RRrr3 = cell(6,2); % 1. All financial; All Macro; All; The first there plus hit
% 1. All firm level
RFA = zcon; RFA(14:18)=1; RRrr3{1,1}=RFA; RRrr3{1,2}=zeros(5,1);
% 2. All macro level
RMA = zcon; RMA(19:24)=1; RRrr3{2,1}=RMA; RRrr3{2,2}=zeros(6,1);
% 3. All firm and macro level
RFMA = RFA+RMA;           RRrr3{3,1}=RFMA; RRrr3{3,2}=zeros(11,1);
% 4. All firm level plus hit
RFA_h=RFA+Rhit;           RRrr3{4,1}=RFA_h; RRrr3{4,2}=zeros(6,1);
% 5. All macro level
RMA_h=RMA+Rhit;           RRrr3{5,1}=RMA_h; RRrr3{5,2}=zeros(7,1);
% 6. All firm and macro level plus hit
RFMA_h=RFMA+Rhit;         RRrr3{6,1}=RFMA_h;RRrr3{6,2}=zeros(12,1);

%% To prepare the data for test
% load DataAndCov_ar1garch11_daily
load DataAndCov_ar1garch11_weekly
% to check whether there are NaN in betas;
a=0;
for i = 1:100
    b = sum(sum(isnan(data{i,4})));
    a= a+b;
end
% % to fix the cov matrix
% for i = 1:100
%    data{i,3}=cov(data{i,4}); 
% end
clearvars -except RRrr1 RRrr2 RRrr3 data
%% To begin the test
% Wald test of bootstrap
% Wald1-Wald3 are 100 by 6 matrix. Each row is firm. Each col is test.
Wald1 = nan(100,6);
Sig1  = nan(100,6);
PosiSig1 = zeros(100,6);
NegaSig1 = zeros(100,6);
K = [2 14:18]; % the indice of X
for i = 1:6
    k = K(i);
    for j = 1:100
        Wald1(j,i)=waldte(data{j,1},data{j,2},RRrr1{i,1},RRrr1{i,2},'bootstrap',data{i,3});
        Sig1(j,i) = sig_level(Wald1(j,i),length(RRrr1{i,2}));
        if data{i,4}(1000,k)>0
            PosiSig1(j,i) = Sig1(j,i);
        elseif data{i,4}(1000,k)<0
            NegaSig1(j,i) = Sig1(j,i);
        end
    end
end

Wald2 = nan(100,6);
Sig2  = nan(100,6);
PosiSig2 = zeros(100,6);
NegaSig2 = zeros(100,6);
K=19:24;
for i = 1:6
    k = K(i);
    for j = 1:100
        Wald2(j,i)=waldte(data{j,1},data{j,2},RRrr2{i,1},RRrr2{i,2},'bootstrap',data{i,3});
        Sig2(j,i) = sig_level(Wald2(j,i),length(RRrr2{i,2}));
        if data{i,4}(1000,k)>0
            PosiSig2(j,i) = Sig2(j,i);
        elseif data{i,4}(1000,k)<0
            NegaSig2(j,i) = Sig2(j,i);
        end
    end
end

Wald3 = nan(100,6);
Sig3  = nan(100,6);
for i = 1:6
    for j = 1:100
        Wald3(j,i)=waldte(data{j,1},data{j,2},RRrr3{i,1},RRrr3{i,2},'bootstrap',data{i,3});
        Sig3(j,i) = sig_level(Wald3(j,i),length(RRrr3{i,2}));
    end
end
% to test the significance at 1%
siglevel = 0;
Asig1f = sum(Sig1>siglevel);
Asig1fp= sum(PosiSig1>siglevel);
Asig1fn= sum(NegaSig1>siglevel);

Asig2f = sum(Sig2>siglevel);
Asig2fp= sum(PosiSig2>siglevel);
Asig2fn= sum(NegaSig2>siglevel);

Asig3f = sum(Sig3>siglevel);
