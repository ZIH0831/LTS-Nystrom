%% CV_catboost Monte Carlo experiment
clear; clc;
tic

%% ================== Experiment configuration ==================
nMC_select=20;pilot_mc_ids=10001:10020;
nMC=100;evaluation_mc_ids=20001:20100;
q=1;R2_target_list=[0.05];sigma_eps_list=[1];T_new_list=[1000];
trnwin_list=[60,120];Time_sampling_stride_list=[2];log_lamlist=-6:1:3;
iterations=500;learning_rate=0.05;depth_list=[2,4,6];
master_seed=1;use_parallel=true;num_workers=50;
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
                    pilot_summary=table();
                    pilot_files=strings(numel(depth_list),1);

                    %% ---------- Pilot 20: select depth ----------
                    for cidx=1:numel(depth_list)
                        depth=depth_list(cidx);
                        [m,r,rs,s,info,hashes]=run_stage(pilot_mc_ids,master_seed, ...
                            T_new,X_ref,q,R2_target,sigma_eps,trnwin,iterations, ...
                            learning_rate,depth,p_best,Y_init,dgp,use_parallel);
                        vals=shared_summarize_vector(m,r,rs,s);
                        T_candidate=make_summary(trnwin,iterations,learning_rate,depth,vals);
                        pilot_summary=[pilot_summary;T_candidate]; %#ok<AGROW>

                        meta=shared_make_meta("CatBoost","pilot",q,R2_target,sigma_eps, ...
                            T_new,trnwin,stride,pilot_mc_ids,"candidate_grid", ...
                            nMC_select,NaN,NaN,NaN,0);
                        meta.model_iterations=iterations;
                        meta.model_learning_rate=learning_rate;
                        meta.model_depth=depth;
                        tag=make_tag("pilot",nMC_select,trnwin,q,R2_target,T_new, ...
                            sigma_eps,iterations,learning_rate,depth);
                        [~,pilot_files(cidx)]=shared_export_vector_result( ...
                            protocol.pilot_dir,tag,T_candidate,m,r,rs,s,info,hashes,meta);
                    end

                    % Prefer a shallower tree when MSE values tie exactly.
                    pilot_summary=sortrows(pilot_summary, ...
                        {'MSE_mean','depth'},{'ascend','ascend'});
                    best=pilot_summary(1,:);
                    selected_depth=best.depth;

                    %% ---------- Evaluation 100: fixed pilot choice ----------
                    [m,r,rs,s,info,hashes]=run_stage(evaluation_mc_ids,master_seed, ...
                        T_new,X_ref,q,R2_target,sigma_eps,trnwin,iterations, ...
                        learning_rate,selected_depth,p_best,Y_init,dgp,use_parallel);
                    vals=shared_summarize_vector(m,r,rs,s);
                    T_summary=make_summary(trnwin,iterations,learning_rate, ...
                        selected_depth,vals);
                    meta=shared_make_meta("CatBoost","evaluation",q,R2_target,sigma_eps, ...
                        T_new,trnwin,stride,evaluation_mc_ids,"pilot_MSE_min", ...
                        nMC_select,NaN,NaN,best.MSE_mean,0);
                    meta.model_iterations=iterations;
                    meta.model_learning_rate=learning_rate;
                    meta.model_depth=selected_depth;
                    tag=make_tag("evaluation",nMC,trnwin,q,R2_target,T_new, ...
                        sigma_eps,iterations,learning_rate,selected_depth);
                    shared_export_vector_result(protocol.evaluation_dir,tag,T_summary, ...
                        m,r,rs,s,info,hashes,meta);

                    row=shared_selection_row("CatBoost",q,R2_target,sigma_eps, ...
                        T_new,trnwin,stride,"pilot_MSE_min",nMC_select,[], ...
                        strjoin(pilot_files,";"));
                    row.pilot_MSE_mean=best.MSE_mean;
                    row.selected_depth=selected_depth;
                    row.candidate_depth=string(mat2str(depth_list));
                    selection_rows{end+1}=row; %#ok<SAGROW>
                end
            end
        end
    end
end
shared_write_selection_file(selection_rows, ...
    fullfile(protocol.pilot_dir,'selected_configurations-catboost.xlsx'));
elapsed=toc;fprintf('\nCatBoost 完成：Pilot选参和独立100次评价均已保存。\n');
fprintf('总运行时间：%.2f 秒（约 %.2f 分钟）。\n',elapsed,elapsed/60);

function T=make_summary(trnwin,iters,lr,depth,vals)
    T=table("CatBoost",trnwin,iters,lr,depth,vals(1),vals(2),vals(3), ...
        vals(4),vals(5),vals(6),vals(7),vals(8),vals(9),vals(10), ...
        'VariableNames',{'method','trnwin','iterations','learning_rate','depth', ...
        'MSE_mean','MSE_std','R2_mean','R2_std','R2_step2_mean', ...
        'R2_step2_std','SR_mean','SR_std','SR_sqrt_mean','SR_sqrt_std'});
end

function tag=make_tag(phase,nMC,trnwin,q,R2,Tnew,sigma,iters,lr,depth)
    tag=sprintf(['catboost_%s_nMC-%d_trnwin-%d_q-%.3f_R2allweak-%.3f_' ...
        'Tnew-%d_sigma-%.3f_iter-%d_lr-%.2f_depth-%d'],char(phase),nMC, ...
        trnwin,q,R2,Tnew,sigma,iters,lr,depth);
end

function [m,r,rs,s,info,hashes]=run_stage(ids,master,Tnew,Xref,q,R2,sigma, ...
        trnwin,iters,lr,depth,p_best,Y_init,dgp,use_parallel)
    n=numel(ids);m=nan(n,1);r=m;rs=m;s=m;info=nan(n,12);hashes=strings(n,1);
    if use_parallel
        parfor mc=1:n
            [a,b,c,d,di,h]=one_mc(mc,ids(mc),master,Tnew,Xref,q,R2,sigma, ...
                trnwin,iters,lr,depth,p_best,Y_init,dgp);
            m(mc)=a;r(mc)=b;rs(mc)=c;s(mc)=d;info(mc,:)=di;hashes(mc)=h;
        end
    else
        for mc=1:n
            [a,b,c,d,di,h]=one_mc(mc,ids(mc),master,Tnew,Xref,q,R2,sigma, ...
                trnwin,iters,lr,depth,p_best,Y_init,dgp);
            m(mc)=a;r(mc)=b;rs(mc)=c;s(mc)=d;info(mc,:)=di;hashes(mc)=h;
        end
    end
end

function [m,r,rs,s,info,digest]=one_mc(mc,mc_id,master,Tnew,Xref,q,R2, ...
        sigma,trnwin,iters,lr,depth,p_best,Y_init,dgp)
    fprintf('CatBoost MC %d (seed ID %d, depth %d)\n',mc,mc_id,depth);
    [X,y,seed,info,digest]=shared_generate_sim_data(mc,master,Tnew,Xref,q,R2, ...
        sigma,p_best,Y_init,dgp,mc_id);
    pred=cat_rolling(X,y,trnwin,iters,lr,depth,seed+200);
    oos=(trnwin+1:numel(y))';
    [m,r,rs,s]=shared_calc_vector_oos_metrics(pred(oos),y(oos));
end

function Yprd=cat_rolling(X,Y,trnwin,iters,lr,depth,seed_model)
    np=py.importlib.import_module('numpy');cat=py.importlib.import_module('catboost');
    T=numel(Y);Yprd=nan(T,1);
    for t=trnwin+1:T
        loc=t-trnwin:t-1;Xtr=X(loc,:);Xte=X(t,:);Ytr=Y(loc);
        scale=std(Xtr,0,1);scale(scale==0)=1;Xtr=Xtr./scale;Xte=Xte./scale;
        Xtrp=np.array(Xtr,pyargs('ndmin',int32(2)));
        Xtep=np.array(Xte,pyargs('ndmin',int32(2)));
        Ytrp=np.array(Ytr(:).',pyargs('ndmin',int32(1)));Ytrp=Ytrp.squeeze();
        model=cat.CatBoostRegressor(pyargs('iterations',int32(iters), ...
            'learning_rate',lr,'depth',int32(depth), ...
            'random_seed',int32(seed_model+t),'thread_count',int32(1), ...
            'verbose',int32(0)));
        model.fit(Xtrp,Ytrp);Yprd(t)=double(model.predict(Xtep));
    end
end
