%% CV_LTS.m
clear; clc;
tic

%% ================== Experiment settings ==================

% ----- Monte Carlo: select with 20 runs, then evaluate with 100 independent runs -----
nMC_select=20;
pilot_mc_ids=10001:10020;
nMC              = 100;
evaluation_mc_ids=20001:20100;

% ----- Parameters for generating (X_new, y_new) -----
q                 = 1;
R2_target_list    = [0.05];
sigma_eps_list    = [1];
T_new_list=[1000];

% ----- LTS Nyström KRR settings -----
trnwin_list       = [60, 120];
kernel            = "RBF";
sampling_method   = "LTS";
Time_sampling_stride_list = [2];

% ----- Regularization parameter grid -----
log_lamlist = -6:1:3;
lamlist     = 10.^log_lamlist;

% ----- Runtime settings (scientific configuration unchanged) -----
master_seed = 1;
use_parallel = true;
num_workers=50;


protocol = shared_validate_protocol( ...
    nMC_select, pilot_mc_ids, nMC, evaluation_mc_ids, ...
    q, R2_target_list, sigma_eps_list, T_new_list, trnwin_list, ...
    Time_sampling_stride_list, log_lamlist, master_seed);
use_parallel = shared_prepare_pool(use_parallel, num_workers);

%% ================== Initialize the aligned-residual DGP ==================
[X, Y, p_best, Y_init] = shared_prepare_data();
dgp_base = shared_prepare_aligned_residual(X, Y);
selection_rows = {};

%% ================== Pilot 20 + Evaluation 100 ==================
for R2_target = R2_target_list
    for sigma_eps = sigma_eps_list
        X_ref = dgp_base.X_ref;
        [dgp, ~] = shared_configure_aligned_residual( ...
            dgp_base, R2_target, q, sigma_eps, master_seed, protocol.result_root);

        for T_new = T_new_list
            for Time_sampling_stride = Time_sampling_stride_list
                for trnwin = trnwin_list
                    % For trnwin 60 use [10,15,20,30]; for 120 use [20,30,40,60].
                    Plist = shared_nystrom_p_grid(trnwin);

                    [mse_p, r2_p, r2s_p, sr_p, dgp_p, hash_p] = run_global_stage( ...
                        pilot_mc_ids, master_seed, T_new, X_ref, q, R2_target, ...
                        sigma_eps, trnwin, kernel, sampling_method, ...
                        Time_sampling_stride, lamlist, Plist, p_best, Y_init, ...
                        dgp, use_parallel);

                    pilot_meta = shared_make_meta( ...
                        "LTS", "pilot", q, R2_target, sigma_eps, ...
                        T_new, trnwin, Time_sampling_stride, pilot_mc_ids, ...
                        "candidate_grid", nMC_select, NaN, NaN, NaN, 0);
                    pilot_tag = make_tag(nMC_select, trnwin, kernel, sampling_method, ...
                        q, R2_target, Time_sampling_stride, T_new, sigma_eps);
                    [T_pilot, ~, pilot_summary_file] = shared_export_grid_result( ...
                        protocol.pilot_dir, pilot_tag, mse_p, r2_p, r2s_p, sr_p, ...
                        Plist, lamlist, dgp_p, hash_p, pilot_meta);

                    best = shared_select_best_grid(T_pilot);
                    selection_rows{end+1} = shared_selection_row( ... %#ok<SAGROW>
                        "LTS", q, R2_target, sigma_eps, T_new, trnwin, ...
                        Time_sampling_stride, "pilot_MSE_min", nMC_select, best, ...
                        pilot_summary_file);

                    eval_P = best.P;
                    eval_lambda = best.lambda;
                    [mse_e, r2_e, r2s_e, sr_e, dgp_e, hash_e] = run_global_stage( ...
                        evaluation_mc_ids, master_seed, T_new, X_ref, q, R2_target, ...
                        sigma_eps, trnwin, kernel, sampling_method, ...
                        Time_sampling_stride, eval_lambda, eval_P, p_best, Y_init, ...
                        dgp, use_parallel);
                    eval_meta = shared_make_meta( ...
                        "LTS", "evaluation", q, R2_target, sigma_eps, ...
                        T_new, trnwin, Time_sampling_stride, evaluation_mc_ids, ...
                        "pilot_MSE_min", nMC_select, eval_P, eval_lambda, ...
                        best.MSE_mean, 0);
                    eval_tag = make_tag(nMC, trnwin, kernel, sampling_method, ...
                        q, R2_target, Time_sampling_stride, T_new, sigma_eps);
                    shared_export_grid_result(protocol.evaluation_dir, eval_tag, ...
                        mse_e, r2_e, r2s_e, sr_e, eval_P, eval_lambda, ...
                        dgp_e, hash_e, eval_meta);
                end
            end
        end
    end
end

shared_write_selection_file(selection_rows, ...
    fullfile(protocol.pilot_dir, 'selected_configurations-LTS.xlsx'));
fprintf('\nLTS 完成：Pilot选参和独立100次评价均已保存。\n');
fprintf('总运行时间：%.2f 秒（约 %.2f 分钟）。\n', toc, toc/60);

%% ================== Local functions ==================
function [mse_mc, r2_mc, r2_step2_mc, sr_mc, dgp_mc, input_hashes] = ...
        run_global_stage(mc_ids, master_seed, T_new, X_ref, q, R2_target, ...
        sigma_eps, trnwin, kernel, sampling_method, stride, lamlist, Plist, ...
        p_best, Y_init, dgp, use_parallel)

    nMC_stage = numel(mc_ids);
    nP = numel(Plist); nL = numel(lamlist);
    dgp_mc = nan(nMC_stage, 12);
    input_hashes = strings(nMC_stage, 1);
    mse_mc = nan(nMC_stage, nP, nL);
    r2_mc = nan(nMC_stage, nP, nL);
    r2_step2_mc = nan(nMC_stage, nP, nL);
    sr_mc = nan(nMC_stage, nP, nL);

    if use_parallel
        parfor mc = 1:nMC_stage
            [m, r, rs, s, info, digest] = MC_oos_metrics( ...
                mc, mc_ids(mc), master_seed, T_new, X_ref, q, R2_target, ...
                sigma_eps, trnwin, kernel, sampling_method, stride, ...
                lamlist, Plist, p_best, Y_init, dgp);
            mse_mc(mc,:,:) = m; r2_mc(mc,:,:) = r;
            r2_step2_mc(mc,:,:) = rs; sr_mc(mc,:,:) = s;
            dgp_mc(mc,:) = info; input_hashes(mc) = digest;
        end
    else
        for mc = 1:nMC_stage
            [m, r, rs, s, info, digest] = MC_oos_metrics( ...
                mc, mc_ids(mc), master_seed, T_new, X_ref, q, R2_target, ...
                sigma_eps, trnwin, kernel, sampling_method, stride, ...
                lamlist, Plist, p_best, Y_init, dgp);
            mse_mc(mc,:,:) = m; r2_mc(mc,:,:) = r;
            r2_step2_mc(mc,:,:) = rs; sr_mc(mc,:,:) = s;
            dgp_mc(mc,:) = info; input_hashes(mc) = digest;
        end
    end
end

function [mse_mat, r2_mat, r2_step2_mat, sr_mat, dgp_info, input_hash] = ...
        MC_oos_metrics(mc, mc_id, master_seed, T_new, X_ref, q, R2_target, ...
        sigma_eps, trnwin, kernel, sampling_method, stride, lamlist, Plist, ...
        p_best, Y_init, dgp)

    fprintf('LTS MC %d (seed ID %d)\n', mc, mc_id);
    [X_use, y_use, ~, dgp_info, input_hash] = shared_generate_sim_data( ...
        mc, master_seed, T_new, X_ref, q, R2_target, sigma_eps, ...
        p_best, Y_init, dgp, mc_id);
    T = length(y_use);
    if trnwin + 1 > T
        error('trnwin=%d leaves no OOS observation for T=%d.', trnwin, T);
    end
    Yprd = shared_global_predictions( ...
        X_use,y_use,trnwin,stride,lamlist,Plist);
    oos = (trnwin+1:T)';
    [mse_mat, r2_mat, r2_step2_mat, sr_mat] = ...
        shared_calc_oos_metrics(Yprd, oos, y_use(oos));
end

function tag = make_tag(nMC, trnwin, kernel, sampling_method, q, R2, stride, T_new, sigma)
    tag = sprintf(['nMC-%d_trnwin-%d_kernel-%s_smethod-%s_q-%.3f_' ...
        'R2allweak-%.3f_stride-%d_Tnew-%d_sigma-%.3f'], ...
        nMC, trnwin, char(kernel), char(sampling_method), q, R2, ...
        stride, T_new, sigma);
end
