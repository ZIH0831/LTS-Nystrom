%% CV_nn Monte Carlo experiment
clear; clc;
tic

%% ================== Experiment configuration ==================
nMC_select=20; pilot_mc_ids=10001:10020;
nMC=100; evaluation_mc_ids=20001:20100;
q=1;R2_target_list=[0.05];sigma_eps_list=[1];T_new_list=[500,1000];
trnwin_list=[60,120];Time_sampling_stride_list=[2];log_lamlist=-6:1:3;
hidden_layer_candidates={[16,8,4],[8,4],4};
first_layer_list=cellfun(@(layers)layers(1),hidden_layer_candidates);
first_epochs=1000;update_epochs=50;
mu=0.001;max_fail=8;regularization=0;goal=1e-8;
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
                    pilot_files=strings(numel(first_layer_list),1);

                    %% ---------- Pilot 20: select first-layer width ----------
                    for cidx=1:numel(first_layer_list)
                        h1=first_layer_list(cidx);
                        hidden_layers=hidden_layer_candidates{cidx};
                        [m,r,rs,s,info,hashes]=run_stage(pilot_mc_ids,master_seed, ...
                            T_new,X_ref,q,R2_target,sigma_eps,trnwin,hidden_layers, ...
                            first_epochs,update_epochs,mu,max_fail,regularization, ...
                            goal,p_best,Y_init,dgp,use_parallel);
                        vals=shared_summarize_vector(m,r,rs,s);
                        T_candidate=make_summary(trnwin,hidden_layers, ...
                            first_epochs,update_epochs,vals);
                        pilot_summary=[pilot_summary;T_candidate]; %#ok<AGROW>

                        meta=shared_make_meta("NN","pilot",q,R2_target,sigma_eps, ...
                            T_new,trnwin,stride,pilot_mc_ids,"candidate_grid", ...
                            nMC_select,NaN,NaN,NaN,0);
                        meta.model_hidden_layers=hidden_layers;
                        meta.model_first_layer_width=h1;
                        meta.model_second_layer_width=layer_width(hidden_layers,2);
                        meta.model_first_epochs=first_epochs;
                        meta.model_update_epochs=update_epochs;
                        meta.model_mu=mu;
                        meta.model_max_fail=max_fail;
                        meta.model_regularization=regularization;
                        meta.model_goal=goal;
                        tag=make_tag("pilot",nMC_select,trnwin,q,R2_target,T_new, ...
                            sigma_eps,hidden_layers);
                        [~,pilot_files(cidx)]=shared_export_vector_result( ...
                            protocol.pilot_dir,tag,T_candidate,m,r,rs,s,info,hashes,meta);
                    end

                    % Prefer a smaller first layer on exact MSE ties.
                    pilot_summary=sortrows(pilot_summary, ...
                        {'MSE_mean','first_layer_width'},{'ascend','ascend'});
                    best=pilot_summary(1,:);
                    selected_h1=best.first_layer_width;
                    selected_idx=find(first_layer_list==selected_h1,1);
                    selected_layers=hidden_layer_candidates{selected_idx};

                    %% ---------- Evaluation 100: fixed pilot choice ----------
                    [m,r,rs,s,info,hashes]=run_stage(evaluation_mc_ids,master_seed, ...
                        T_new,X_ref,q,R2_target,sigma_eps,trnwin,selected_layers, ...
                        first_epochs,update_epochs,mu,max_fail,regularization, ...
                        goal,p_best,Y_init,dgp,use_parallel);
                    vals=shared_summarize_vector(m,r,rs,s);
                    T_summary=make_summary(trnwin,selected_layers, ...
                        first_epochs,update_epochs,vals);
                    meta=shared_make_meta("NN","evaluation",q,R2_target,sigma_eps, ...
                        T_new,trnwin,stride,evaluation_mc_ids,"pilot_MSE_min", ...
                        nMC_select,NaN,NaN,best.MSE_mean,0);
                    meta.model_hidden_layers=selected_layers;
                    meta.model_first_layer_width=selected_h1;
                    meta.model_second_layer_width=layer_width(selected_layers,2);
                    meta.model_first_epochs=first_epochs;
                    meta.model_update_epochs=update_epochs;
                    meta.model_mu=mu;
                    meta.model_max_fail=max_fail;
                    meta.model_regularization=regularization;
                    meta.model_goal=goal;
                    tag=make_tag("evaluation",nMC,trnwin,q,R2_target,T_new, ...
                        sigma_eps,selected_layers);
                    shared_export_vector_result(protocol.evaluation_dir,tag,T_summary, ...
                        m,r,rs,s,info,hashes,meta);

                    row=shared_selection_row("NN",q,R2_target,sigma_eps,T_new, ...
                        trnwin,stride,"pilot_MSE_min",nMC_select,[], ...
                        strjoin(pilot_files,";"));
                    row.pilot_MSE_mean=best.MSE_mean;
                    row.selected_first_layer_width=selected_h1;
                    row.selected_hidden_layers=string(mat2str(selected_layers));
                    row.candidate_first_layer_width=string(mat2str(first_layer_list));
                    candidate_labels=cellfun(@mat2str,hidden_layer_candidates, ...
                        'UniformOutput',false);
                    row.candidate_hidden_layers=string(strjoin(candidate_labels,';'));
                    selection_rows{end+1}=row; %#ok<SAGROW>
                end
            end
        end
    end
end
shared_write_selection_file(selection_rows, ...
    fullfile(protocol.pilot_dir,'selected_configurations-nn.xlsx'));
elapsed=toc;fprintf('\nNN 完成：Pilot选参和独立100次评价均已保存。\n');
fprintf('总运行时间：%.2f 秒（约 %.2f 分钟）。\n',elapsed,elapsed/60);

function T=make_summary(trnwin,layers,first_epochs,update_epochs,vals)
    T=table("NN",trnwin,string(mat2str(layers)),layers(1), ...
        layer_width(layers,2), ...
        first_epochs,update_epochs,vals(1),vals(2),vals(3),vals(4), ...
        vals(5),vals(6),vals(7),vals(8),vals(9),vals(10), ...
        'VariableNames',{'method','trnwin','hidden_layers','first_layer_width', ...
        'second_layer_width','first_epochs','update_epochs','MSE_mean','MSE_std', ...
        'R2_mean','R2_std','R2_step2_mean','R2_step2_std','SR_mean','SR_std', ...
        'SR_sqrt_mean','SR_sqrt_std'});
end

function tag=make_tag(phase,nMC,trnwin,q,R2,Tnew,sigma,layers)
    layer_tag=strjoin(string(layers),'x');
    tag=sprintf(['nn_%s_nMC-%d_trnwin-%d_q-%.3f_R2allweak-%.3f_' ...
        'Tnew-%d_sigma-%.3f_layers-%s'],char(phase),nMC,trnwin,q,R2, ...
        Tnew,sigma,char(layer_tag));
end

function [m,r,rs,s,info,hashes]=run_stage(ids,master,Tnew,Xref,q,R2,sigma, ...
        trnwin,layers,first_epochs,update_epochs,mu,max_fail,regularization, ...
        goal,p_best,Y_init,dgp,use_parallel)
    n=numel(ids);m=nan(n,1);r=m;rs=m;s=m;info=nan(n,12);hashes=strings(n,1);
    if use_parallel
        parfor mc=1:n
            [a,b,c,d,di,h]=one_mc(mc,ids(mc),master,Tnew,Xref,q,R2,sigma, ...
                trnwin,layers,first_epochs,update_epochs,mu,max_fail, ...
                regularization,goal,p_best,Y_init,dgp);
            m(mc)=a;r(mc)=b;rs(mc)=c;s(mc)=d;info(mc,:)=di;hashes(mc)=h;
        end
    else
        for mc=1:n
            [a,b,c,d,di,h]=one_mc(mc,ids(mc),master,Tnew,Xref,q,R2,sigma, ...
                trnwin,layers,first_epochs,update_epochs,mu,max_fail, ...
                regularization,goal,p_best,Y_init,dgp);
            m(mc)=a;r(mc)=b;rs(mc)=c;s(mc)=d;info(mc,:)=di;hashes(mc)=h;
        end
    end
end

function [m,r,rs,s,info,digest]=one_mc(mc,mc_id,master,Tnew,Xref,q,R2, ...
        sigma,trnwin,layers,first_epochs,update_epochs,mu,max_fail, ...
        regularization,goal,p_best,Y_init,dgp)
    fprintf('NN MC %d (seed ID %d, hidden %s)\n', ...
        mc,mc_id,mat2str(layers));
    [X,y,seed,info,digest]=shared_generate_sim_data(mc,master,Tnew,Xref,q,R2, ...
        sigma,p_best,Y_init,dgp,mc_id);
    pred=nn_rolling(X,y,trnwin,layers,first_epochs,update_epochs,mu, ...
        max_fail,regularization,goal,seed+200);
    oos=(trnwin+1:numel(y))';
    [m,r,rs,s]=shared_calc_vector_oos_metrics(pred(oos),y(oos));
end

function Yprd=nn_rolling(X,Y,trnwin,layers,first_epochs,update_epochs,mu, ...
        max_fail,regularization,goal,seed_model)
    T=numel(Y);Yprd=nan(T,1);net=[];
    for t=trnwin+1:T
        loc=t-trnwin:t-1;Xtr=X(loc,:);Xte=X(t,:);Ytr=Y(loc);
        scale=std(Xtr,0,1);scale(scale==0)=1;Xtr=Xtr./scale;Xte=Xte./scale;
        rng(seed_model,'threefry');
        if isempty(net)
            net=feedforwardnet(layers);net.trainFcn='trainlm';
            net.trainParam.epochs=first_epochs;net.trainParam.showWindow=false;
            net.trainParam.showCommandLine=false;
        else
            net.trainParam.epochs=update_epochs;
        end
        net.trainParam.mu=mu;
        net.trainParam.max_fail=max_fail;
        net.trainParam.goal=goal;
        net.performParam.regularization=regularization;
        net=train(net,Xtr',Ytr');Yprd(t)=net(Xte')';
    end
end

function value=layer_width(layers,index)
    if index<=numel(layers)
        value=layers(index);
    else
        value=NaN;
    end
end
