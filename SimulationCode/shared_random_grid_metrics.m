function [mse,r2,r2s,sr,mse_e,r2_e,r2s_e,sr_e] = ...
        shared_random_grid_metrics(X,Y,mc_id,n,trnwin,stride,lamlist,Plist,reps)
%SHARED_RANDOM_GRID_METRICS Exact exploration Random/Ensemble computation.

T=numel(Y); nP=numel(Plist); nL=numel(lamlist);
oos=(trnwin+1:T)'; ytrue=Y(oos);
sum_prediction=zeros(T,nP,nL);
sums=zeros(nP,nL,4);
canonical_grid=shared_nystrom_p_grid(trnwin);
for rep=1:reps
    prediction=nan(T,nP,nL);
    for t=trnwin+1:T
        loc=t-trnwin:t-1; Xt=X(loc,:); yt=Y(loc); xnew=X(t,:);
        Kfull=KernelMetric([Xt;xnew],[Xt;xnew],"RBF");
        for p=1:nP
            P=Plist(p); canonical_p=find(canonical_grid==P,1);
            assert(~isempty(canonical_p),'P is outside the canonical grid.');
            max_start=trnwin-(P-1)*stride;
            start=shared_random_start_index( ...
                mc_id,n,trnwin,t,canonical_p,rep,stride,max_start);
            selected=start:stride:start+(P-1)*stride;
            C=Kfull(1:trnwin,selected);
            B=Kfull(selected,selected);
            Ktest=Kfull(trnwin+1,selected);
            right=C'*yt;
            for l=1:nL
                prediction(t,p,l)=Ktest*(pinv(C'*C+ ...
                    lamlist(l)*trnwin^2*B)*right);
            end
        end
    end
    sum_prediction=sum_prediction+prediction;
    [a,b,c,d]=shared_calc_oos_metrics(prediction,oos,ytrue);
    sums(:,:,1)=sums(:,:,1)+a; sums(:,:,2)=sums(:,:,2)+b;
    sums(:,:,3)=sums(:,:,3)+c; sums(:,:,4)=sums(:,:,4)+d;
end
sums=sums/reps;
mse=sums(:,:,1); r2=sums(:,:,2); r2s=sums(:,:,3); sr=sums(:,:,4);
[mse_e,r2_e,r2s_e,sr_e]=shared_calc_oos_metrics( ...
    sum_prediction/reps,oos,ytrue);
end
