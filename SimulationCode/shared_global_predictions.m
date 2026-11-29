function Yprd=shared_global_predictions(X,Y,trnwin,stride,lamlist,Plist)
%SHARED_GLOBAL_PREDICTIONS LTS rolling prediction grid.

T=numel(Y); nP=numel(Plist); nL=numel(lamlist);
Yprd=nan(T,nP,nL);
for t=trnwin+1:T
    loc=t-trnwin:t-1; Xt=X(loc,:); yt=Y(loc); xnew=X(t,:);
    Kfull=KernelMetric([Xt;xnew],[Xt;xnew],"RBF");
    for p=1:nP
        selected=time_series_sampling_adaptive_new_global(Xt,Plist(p),stride);
        C=Kfull(1:trnwin,selected);
        B=Kfull(selected,selected);
        Ktest=Kfull(trnwin+1,selected);
        right=C'*yt;
        for l=1:nL
            Yprd(t,p,l)=Ktest*(pinv(C'*C+ ...
                lamlist(l)*trnwin^2*B)*right);
        end
    end
end
end
