function inxs = time_series_sampling_adaptive_new_global(X,P,stride)
%TIME_SERIES_SAMPLING_ADAPTIVE_NEW_GLOBAL Winning zscore/gamma-24 selector.

cfg=experiment_config();
N=size(X,1);
m=N-(P-1)*stride;
if m<1, error('P/stride exceeds the training window.'); end
candidate_X=X(1:m,:);
sigma=std(candidate_X,0,1); sigma(~isfinite(sigma)|sigma==0)=1;
candidate_X=(candidate_X-mean(candidate_X,1))./sigma;
D2=pdist2(candidate_X,candidate_X,'euclidean').^2;
K=exp(-D2/(2*cfg.leverage_gamma));
lambda_lev=1/sqrt(m);
scores=real(diag(K*((K+m*lambda_lev*eye(m))\eye(m))));
[~,start_idx]=max(scores);
inxs=start_idx:stride:start_idx+(P-1)*stride;
end
