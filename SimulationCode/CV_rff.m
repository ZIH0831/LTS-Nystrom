%% CV_rff Monte Carlo experiment
clear; clc;
tic

%% ================== Experiment configuration ==================
nMC_select=20;
pilot_mc_ids=10001:10020;
nMC               = 100;
evaluation_mc_ids=20001:20100;

q                 = 1;
R2_target_list    = [0.05];
sigma_eps_list    = [1];
T_new_list=[1000];

trnwin_list       = [60, 120];
Time_sampling_stride_list = [2]; % Scenario metadata; RFF does not subsample time points.
gamma             = 2;
Plist              = [12000];
rff_avg_reps       = 100;

log_lamlist = -6:1:3;
lamlist     = 10.^log_lamlist;

master_seed = 1;
use_parallel = true;
num_workers=50;


protocol = shared_validate_protocol(nMC_select,pilot_mc_ids,nMC,evaluation_mc_ids, ...
    q,R2_target_list,sigma_eps_list,T_new_list,trnwin_list, ...
    Time_sampling_stride_list,log_lamlist,master_seed);
use_parallel = shared_prepare_pool(use_parallel,num_workers);

%% ================== aligned-residual DGP ==================
[X,Y,p_best,Y_init]=shared_prepare_data();
dgp_base=shared_prepare_aligned_residual(X,Y);
selection_rows={};

for R2_target=R2_target_list
    for sigma_eps=sigma_eps_list
        X_ref=dgp_base.X_ref;
        [dgp,~]=shared_configure_aligned_residual(dgp_base,R2_target,q,sigma_eps, ...
            master_seed,protocol.result_root);
        for T_new=T_new_list
            for stride=Time_sampling_stride_list
                for trnwin=trnwin_list
                    [m,r,rs,s,me,re,rse,se,info,hashes]=run_rff_stage( ...
                        pilot_mc_ids,master_seed,T_new,X_ref,q,R2_target, ...
                        sigma_eps,trnwin,lamlist,Plist,gamma,rff_avg_reps, ...
                        p_best,Y_init,dgp,use_parallel);

                    tag=make_tag("rff_",nMC_select,trnwin,q,R2_target,T_new, ...
                        sigma_eps,gamma,max(Plist),rff_avg_reps);
                    meta=shared_make_meta("RFF","pilot",q,R2_target,sigma_eps, ...
                        T_new,trnwin,stride,pilot_mc_ids,"candidate_grid", ...
                        nMC_select,NaN,NaN,NaN,0);
                    [Tp,~,filep]=shared_export_grid_result(protocol.pilot_dir,tag, ...
                        m,r,rs,s,Plist,lamlist,info,hashes,meta);

                    tage=make_tag("ensemble_rff_",nMC_select,trnwin,q,R2_target, ...
                        T_new,sigma_eps,gamma,max(Plist),rff_avg_reps);
                    metae=shared_make_meta("RFF ensemble","pilot",q,R2_target, ...
                        sigma_eps,T_new,trnwin,stride,pilot_mc_ids, ...
                        "candidate_grid",nMC_select,NaN,NaN,NaN,0);
                    [Tpe,~,filepe]=shared_export_grid_result(protocol.pilot_dir,tage, ...
                        me,re,rse,se,Plist,lamlist,info,hashes,metae);

                    best=shared_select_best_grid(Tp);
                    beste=shared_select_best_grid(Tpe);
                    selection_rows{end+1}=shared_selection_row("RFF",q,R2_target, ... %#ok<SAGROW>
                        sigma_eps,T_new,trnwin,stride,"pilot_MSE_min", ...
                        nMC_select,best,filep);
                    selection_rows{end+1}=shared_selection_row("RFF ensemble",q, ... %#ok<SAGROW>
                        R2_target,sigma_eps,T_new,trnwin,stride,"pilot_MSE_min", ...
                        nMC_select,beste,filepe);

                    eval_lamlist=unique([best.lambda,beste.lambda],'stable');
                    [m,r,rs,s,me,re,rse,se,info,hashes]=run_rff_stage( ...
                        evaluation_mc_ids,master_seed,T_new,X_ref,q,R2_target, ...
                        sigma_eps,trnwin,eval_lamlist,Plist,gamma,rff_avg_reps, ...
                        p_best,Y_init,dgp,use_parallel);
                    [m1,r1,rs1,s1]=select_lambda(m,r,rs,s,eval_lamlist,best.lambda);
                    meta=shared_make_meta("RFF","evaluation",q,R2_target,sigma_eps, ...
                        T_new,trnwin,stride,evaluation_mc_ids,"pilot_MSE_min", ...
                        nMC_select,best.P,best.lambda,best.MSE_mean,0);
                    tag=make_tag("rff_",nMC,trnwin,q,R2_target,T_new,sigma_eps, ...
                        gamma,max(Plist),rff_avg_reps);
                    shared_export_grid_result(protocol.evaluation_dir,tag,m1,r1,rs1,s1, ...
                        best.P,best.lambda,info,hashes,meta);

                    [m1,r1,rs1,s1]=select_lambda(me,re,rse,se,eval_lamlist,beste.lambda);
                    meta=shared_make_meta("RFF ensemble","evaluation",q,R2_target, ...
                        sigma_eps,T_new,trnwin,stride,evaluation_mc_ids, ...
                        "pilot_MSE_min",nMC_select,beste.P,beste.lambda,beste.MSE_mean,0);
                    tag=make_tag("ensemble_rff_",nMC,trnwin,q,R2_target,T_new, ...
                        sigma_eps,gamma,max(Plist),rff_avg_reps);
                    shared_export_grid_result(protocol.evaluation_dir,tag,m1,r1,rs1,s1, ...
                        beste.P,beste.lambda,info,hashes,meta);
                end
            end
        end
    end
end

shared_write_selection_file(selection_rows, ...
    fullfile(protocol.pilot_dir,'selected_configurations-rff.xlsx'));
elapsed=toc;
fprintf('\nRFF/Ensemble RFF 完成：%.2f 秒（%.2f 分钟）。\n',elapsed,elapsed/60);

%% ================== Local functions ==================
function [m,r,rs,s,me,re,rse,se,info,hashes]=run_rff_stage( ...
        mc_ids,master_seed,Tnew,Xref,q,R2,sigma,trnwin,lamlist,Plist, ...
        gamma,reps,p_best,Y_init,dgp,use_parallel)
    n=numel(mc_ids); np=numel(Plist); nl=numel(lamlist);
    m=nan(n,np,nl);r=m;rs=m;s=m;me=m;re=m;rse=m;se=m;
    info=nan(n,12);hashes=strings(n,1);
    if use_parallel
        parfor mc=1:n
            [a,b,c,d,ae,be,ce,de,di,h]=one_mc(mc,mc_ids(mc),master_seed, ...
                Tnew,Xref,q,R2,sigma,trnwin,lamlist,Plist,gamma,reps, ...
                p_best,Y_init,dgp);
            m(mc,:,:)=a;r(mc,:,:)=b;rs(mc,:,:)=c;s(mc,:,:)=d;
            me(mc,:,:)=ae;re(mc,:,:)=be;rse(mc,:,:)=ce;se(mc,:,:)=de;
            info(mc,:)=di;hashes(mc)=h;
        end
    else
        for mc=1:n
            [a,b,c,d,ae,be,ce,de,di,h]=one_mc(mc,mc_ids(mc),master_seed, ...
                Tnew,Xref,q,R2,sigma,trnwin,lamlist,Plist,gamma,reps, ...
                p_best,Y_init,dgp);
            m(mc,:,:)=a;r(mc,:,:)=b;rs(mc,:,:)=c;s(mc,:,:)=d;
            me(mc,:,:)=ae;re(mc,:,:)=be;rse(mc,:,:)=ce;se(mc,:,:)=de;
            info(mc,:)=di;hashes(mc)=h;
        end
    end
end

function [m,r,rs,s,me,re,rse,se,info,digest]=one_mc(mc,mc_id,master_seed, ...
        Tnew,Xref,q,R2,sigma,trnwin,lamlist,Plist,gamma,reps,p_best,Y_init,dgp)
    fprintf('RFF MC %d (seed ID %d)\n',mc,mc_id);
    [X,y,seed,info,digest]=shared_generate_sim_data(mc,master_seed,Tnew, ...
        Xref,q,R2,sigma,p_best,Y_init,dgp,mc_id);
    T=numel(y);oos=(trnwin+1:T)';truth=y(oos);
    predsum=zeros(T,numel(Plist),numel(lamlist));
    sums=zeros(numel(Plist),numel(lamlist),4);
    for rep=1:reps
        pred=rff_rolling(X,y,trnwin,lamlist,Plist,gamma,seed+200+rep-1);
        predsum=predsum+pred;
        [a,b,c,d]=shared_calc_oos_metrics(pred,oos,truth);
        sums(:,:,1)=sums(:,:,1)+a;sums(:,:,2)=sums(:,:,2)+b;
        sums(:,:,3)=sums(:,:,3)+c;sums(:,:,4)=sums(:,:,4)+d;
    end
    sums=sums/reps;m=sums(:,:,1);r=sums(:,:,2);rs=sums(:,:,3);s=sums(:,:,4);
    [me,re,rse,se]=shared_calc_oos_metrics(predsum/reps,oos,truth);
end

function Yprd=rff_rolling(X,Y,trnwin,lamlist,Plist,gamma,seed)
    T=numel(Y);d=size(X,2);np=numel(Plist);nl=numel(lamlist);
    % Match the original process-worker stream explicitly on every machine.
    stream=RandStream('Threefry','Seed',seed);
    W=randn(stream,max(floor(Plist/2)),d);
    Yprd=nan(T,np,nl);
    for pidx=1:np
        halfp=floor(Plist(pidx)/2);w=W(1:halfp,:);
        Z=[cos(gamma*(X*w')),sin(gamma*(X*w'))];
        for t=trnwin+1:T
            loc=t-trnwin:t-1;Ztr=Z(loc,:);Zte=Z(t,:);yst=Y(loc);
            scale=std(Ztr,0,1);scale(scale==0)=1;
            Ztr=Ztr./scale;Zte=Zte./scale;
            if halfp<=trnwin
                B=ridgesvd(yst,Ztr,lamlist*trnwin);
            else
                B=get_beta(yst,Ztr,lamlist);
            end
            Yprd(t,pidx,:)=Zte*B;
        end
    end
end

function [m,r,rs,s]=select_lambda(m0,r0,rs0,s0,lamlist,lambda)
    il=find(abs(log10(lamlist)-log10(lambda))<1e-12,1);n=size(m0,1);
    if isempty(il),error('Selected RFF lambda missing from evaluation union.');end
    m=reshape(m0(:,:,il),[n,1,1]);r=reshape(r0(:,:,il),[n,1,1]);
    rs=reshape(rs0(:,:,il),[n,1,1]);s=reshape(s0(:,:,il),[n,1,1]);
end

function tag=make_tag(prefix,nMC,trnwin,q,R2,Tnew,sigma,gamma,maxP,reps)
    tag=sprintf(['%snMC-%d_trnwin-%d_q-%.3f_R2allweak-%.3f_Tnew-%d_' ...
        'sigma-%.3f_gamma-%.2f_maxP-%d_rffreps-%d'],char(prefix),nMC, ...
        trnwin,q,R2,Tnew,sigma,gamma,maxP,reps);
end
