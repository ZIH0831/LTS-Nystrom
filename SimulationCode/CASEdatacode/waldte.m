function [Wald] = waldte(Y,X,R,r,type,Cov)
%Wald test
beta_ols =(X'*X)\(X'*Y);
if strcmp(type,'ols')
    Resid = Y-X*beta_ols;
    A = X'*X;
    ResiddotX = Resid.*X;
    BN = ResiddotX'* ResiddotX;
    Avar_beta = A\BN/A;
    Wald = (R*beta_ols-r)'/(R*Avar_beta*R')*(R*beta_ols-r);
elseif strcmp(type,'bootstrap')
    Wald = (R*beta_ols-r)'/(R*Cov*R')*(R*beta_ols-r);
end
end

