%% CV_rf Monte Carlo experiment
clear; clc;
tic

%% ================== Experiment configuration ==================
nMC_select=20; pilot_mc_ids=10001:10020;
nMC=100; evaluation_mc_ids=20001:20100;
q=1; R2_target_list=[0.05]; sigma_eps_list=[1]; T_new_list=[500,1000];
trnwin_list=[60,120]; Time_sampling_stride_list=[2];
log_lamlist=-6:1:3; % Common protocol grid; RF does not use lambda.
nTree=500;
min_leaf_divisors=[36,24,12]; % MinLeafSize=round(trnwin./min_leaf_divisors)
predictor_rule="all";
inBagFraction=0.75;
sampleWithReplacement=false;
master_seed=1; use_parallel=true; num_workers=20;
protocol=shared_validate_protocol(nMC_select,pilot_mc_ids,nMC,evaluation_mc_ids, ...
    q,R2_target_list,sigma_eps_list,T_new_list,trnwin_list, ...
    Time_sampling_stride_list,log_lamlist,master_seed);
use_parallel=shared_prepare_pool(use_parallel,num_workers);
[X,Y,p_best,Y_init]=shared_prepare_data();dgp_base=shared_prepare_aligned_residual(X,Y);
selection_rows={};

for R2_target=R2_target_list
    for sigma_eps=sigma_eps_list
        X_ref=dgp_base.X_ref;
        [dgp,~]=shared_configure_aligned_residual(dgp_base,R2_target,q,sigma_eps, ...
            master_seed,protocol.result_root);
        for T_new=T_new_list
            for stride=Time_sampling_stride_list
                for trnwin=trnwin_list
                    min_leaf_list=unique(max(1,round(trnwin./min_leaf_divisors)), ...
                        'stable');
                    pilot_summary=table();
                    pilot_files=strings(numel(min_leaf_list),1);

                    %% ---------- Pilot 20: select MinLeafSize ----------
                    for cidx=1:numel(min_leaf_list)
                        minLeafSize=min_leaf_list(cidx);
                        [m,r,rs,s,info,hashes]=run_stage(pilot_mc_ids, ...
                            master_seed,T_new,X_ref,q,R2_target,sigma_eps,trnwin, ...
                            nTree,minLeafSize,predictor_rule,inBagFraction, ...
                            sampleWithReplacement,p_best,Y_init,dgp,use_parallel);
                        vals=shared_summarize_vector(m,r,rs,s);
                        T_candidate=make_summary(trnwin,nTree,minLeafSize,vals);
                        pilot_summary=[pilot_summary;T_candidate]; %#ok<AGROW>

                        meta=shared_make_meta("RF","pilot",q,R2_target,sigma_eps, ...
                            T_new,trnwin,stride,pilot_mc_ids,"candidate_grid", ...
                            nMC_select,NaN,NaN,NaN,0);
                        meta.model_nTree=nTree;
                        meta.model_minLeafSize=minLeafSize;
                        meta.model_NumPredictorsToSample=size(X_ref,2)+1;
                        meta.model_InBagFraction=inBagFraction;
                        meta.model_SampleWithReplacement=double(sampleWithReplacement);
                        tag=make_tag("pilot",nMC_select,trnwin,q,R2_target,T_new, ...
                            sigma_eps,nTree,minLeafSize);
                        [~,pilot_files(cidx)]=shared_export_vector_result( ...
                            protocol.pilot_dir,tag,T_candidate,m,r,rs,s,info,hashes,meta);
                    end

                    % Prefer a larger MinLeafSize (a simpler tree) on exact MSE ties.
                    pilot_summary=sortrows(pilot_summary, ...
                        {'MSE_mean','minLeafSize'},{'ascend','descend'});
                    best=pilot_summary(1,:);
                    selected_minLeafSize=best.minLeafSize;

                    %% ---------- Evaluation 100: fixed pilot choice ----------
                    [m,r,rs,s,info,hashes]=run_stage(evaluation_mc_ids, ...
                        master_seed,T_new,X_ref,q,R2_target,sigma_eps,trnwin, ...
                        nTree,selected_minLeafSize,predictor_rule,inBagFraction, ...
                        sampleWithReplacement,p_best,Y_init,dgp,use_parallel);
                    vals=shared_summarize_vector(m,r,rs,s);
                    T_summary=make_summary(trnwin,nTree,selected_minLeafSize,vals);
                    meta=shared_make_meta("RF","evaluation",q,R2_target,sigma_eps, ...
                        T_new,trnwin,stride,evaluation_mc_ids,"pilot_MSE_min", ...
                        nMC_select,NaN,NaN,best.MSE_mean,0);
                    meta.model_nTree=nTree;
                    meta.model_minLeafSize=selected_minLeafSize;
                    meta.model_NumPredictorsToSample=size(X_ref,2)+1;
                    meta.model_InBagFraction=inBagFraction;
                    meta.model_SampleWithReplacement=double(sampleWithReplacement);
                    tag=make_tag("evaluation",nMC,trnwin,q,R2_target,T_new, ...
                        sigma_eps,nTree,selected_minLeafSize);
                    shared_export_vector_result(protocol.evaluation_dir,tag,T_summary, ...
                        m,r,rs,s,info,hashes,meta);

                    row=shared_selection_row("RF",q,R2_target,sigma_eps,T_new, ...
                        trnwin,stride,"pilot_MSE_min",nMC_select,[], ...
                        strjoin(pilot_files,";"));
                    row.pilot_MSE_mean=best.MSE_mean;
                    row.selected_minLeafSize=selected_minLeafSize;
                    row.candidate_minLeafSize=string(mat2str(min_leaf_list));
                    selection_rows{end+1}=row; %#ok<SAGROW>
                end
            end
        end
    end
end
shared_write_selection_file(selection_rows, ...
    fullfile(protocol.pilot_dir,'selected_configurations-rf.xlsx'));
elapsed=toc;fprintf('\nRF 完成：Pilot选参和独立100次评价均已保存。\n');
fprintf('总运行时间：%.2f 秒（约 %.2f 分钟）。\n',elapsed,elapsed/60);

function T=make_summary(trnwin,nTree,minLeafSize,vals)
    T=table("RF",trnwin,nTree,minLeafSize,vals(1),vals(2),vals(3), ...
        vals(4),vals(5),vals(6),vals(7),vals(8),vals(9),vals(10), ...
        'VariableNames',{'method','trnwin','nTree','minLeafSize','MSE_mean', ...
        'MSE_std','R2_mean','R2_std','R2_step2_mean','R2_step2_std', ...
        'SR_mean','SR_std','SR_sqrt_mean','SR_sqrt_std'});
end

function tag=make_tag(phase,nMC,trnwin,q,R2,Tnew,sigma,nTree,minLeafSize)
    tag=sprintf(['rf_%s_nMC-%d_trnwin-%d_q-%.3f_R2allweak-%.3f_' ...
        'Tnew-%d_sigma-%.3f_nTree-%d_minLeaf-%d'],char(phase),nMC,trnwin, ...
        q,R2,Tnew,sigma,nTree,minLeafSize);
end

function [m,r,rs,s,info,hashes]=run_stage(ids,master,Tnew,Xref,q,R2,sigma, ...
        trnwin,nTree,minLeafSize,predictorRule,inBagFraction, ...
        sampleWithReplacement,p_best,Y_init,dgp,use_parallel)
    n=numel(ids);m=nan(n,1);r=m;rs=m;s=m;info=nan(n,12);hashes=strings(n,1);
    if use_parallel
        parfor mc=1:n
            [a,b,c,d,di,h]=one_mc( ...
                mc,ids(mc),master,Tnew,Xref,q,R2,sigma,trnwin,nTree, ...
                minLeafSize,predictorRule,inBagFraction, ...
                sampleWithReplacement,p_best,Y_init,dgp);
            m(mc)=a;r(mc)=b;rs(mc)=c;s(mc)=d;info(mc,:)=di;hashes(mc)=h;
        end
    else
        for mc=1:n
            [a,b,c,d,di,h]=one_mc( ...
                mc,ids(mc),master,Tnew,Xref,q,R2,sigma,trnwin,nTree, ...
                minLeafSize,predictorRule,inBagFraction, ...
                sampleWithReplacement,p_best,Y_init,dgp);
            m(mc)=a;r(mc)=b;rs(mc)=c;s(mc)=d;info(mc,:)=di;hashes(mc)=h;
        end
    end
end

function [m,r,rs,s,info,digest]=one_mc(mc,mc_id,master,Tnew,Xref,q,R2, ...
        sigma,trnwin,nTree,minLeafSize,predictorRule,inBagFraction, ...
        sampleWithReplacement,p_best,Y_init,dgp)
    fprintf('RF MC %d (seed ID %d, MinLeafSize %d)\n',mc,mc_id,minLeafSize);
    [X,y,seed,info,digest]=shared_generate_sim_data(mc,master,Tnew,Xref,q,R2, ...
        sigma,p_best,Y_init,dgp,mc_id);
    pred=rf_rolling(X,y,trnwin,nTree,minLeafSize,predictorRule, ...
        inBagFraction,sampleWithReplacement,seed+200);
    oos=(trnwin+1:numel(y))';
    [m,r,rs,s]=shared_calc_vector_oos_metrics(pred(oos),y(oos));
end

function Yprd=rf_rolling(X,Y,trnwin,nTree,minLeafSize,predictorRule, ...
        inBagFraction,sampleWithReplacement,seed_model)
    T=numel(Y);Yprd=nan(T,1);
    if string(predictorRule)~="all"
        error('CV_rf:PredictorRule','Unsupported predictor rule: %s',predictorRule);
    end
    nPredSample=size(X,2);
    sampleWithReplacementOptions={'off','on'};
    for t=trnwin+1:T
        loc=t-trnwin:t-1;Xtr=X(loc,:);Xte=X(t,:);Ytr=Y(loc);
        scale=std(Xtr,0,1);scale(scale==0)=1;Xtr=Xtr./scale;Xte=Xte./scale;
        rng(seed_model+t,'threefry');
        mdl=TreeBagger(nTree,Xtr,Ytr,'Method','regression', ...
            'NumPredictorsToSample',nPredSample,'MinLeafSize',minLeafSize, ...
            'InBagFraction',inBagFraction, ...
            'SampleWithReplacement',sampleWithReplacementOptions{1+sampleWithReplacement});
        Yprd(t)=predict(mdl,Xte);
    end
end
