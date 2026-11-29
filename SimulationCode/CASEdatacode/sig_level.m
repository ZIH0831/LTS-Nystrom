function level = sig_level(Wald,Q)
% Wald is the Wald statistics
% Q is the parameter

if Wald >= chi2inv(1-0.01,Q)
    level = 3;
elseif Wald >= chi2inv(1-0.05,Q)
    level = 2;
elseif Wald >= chi2inv(1-0.10,Q)
    level = 1;
else
    level = 0;
end

