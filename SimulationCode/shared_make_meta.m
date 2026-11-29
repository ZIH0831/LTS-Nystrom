function meta = shared_make_meta(method, phase, q, R2_target, sigma_eps, ...
        T_new, trnwin, stride, mc_ids, selection_status, nMC_select, ...
        selected_P, selected_lambda, pilot_MSE_mean, sampling_seed_offset)
%SHARED_MAKE_META Build the scalar metadata contract used by all CV scripts.

    meta.method = string(method);
    meta.phase = string(phase);
    meta.q = q;
    meta.R2_target = R2_target;
    meta.sigma_eps = sigma_eps;
    meta.T_new = T_new;
    meta.trnwin = trnwin;
    meta.stride = stride;
    meta.nMC = numel(mc_ids);
    meta.mc_id_first = mc_ids(1);
    meta.mc_id_last = mc_ids(end);
    meta.selection_status = string(selection_status);
    meta.nMC_select = nMC_select;
    meta.selected_P = selected_P;
    meta.selected_lambda = selected_lambda;
    meta.pilot_MSE_mean = pilot_MSE_mean;
    meta.sampling_seed_offset = sampling_seed_offset;
    meta.dgp_name = "arfirst_kappa_snr";
    meta.residual_sampling = "circular_block_bootstrap_block54";
    if string(method) == "LTS"
        meta.global_mode = "zscore_fixed_gamma24_sqrt_m";
    else
        meta.global_mode = "not_applicable";
    end
    cfg = experiment_config();
    meta.dgp_branch = cfg.branch.id;
    meta.dgp_kappa = cfg.expected_kappa;
    meta.dgp_master_length = cfg.master_length;
    meta.dgp_tail_nested = true;
    meta.model_prediction_kernel_gammas = cfg.prediction_gammas;
    meta.model_penalty_power = cfg.penalty_power;
end
