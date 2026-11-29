function [X,y,signal,innovations,diagnostics] = ...
    simulate_fixedx_calibrated_dgp(dgp,protocol,mc_id,cfg)
%SIMULATE_FIXEDX_CALIBRATED_DGP Generate exactly one 1000-period master path.

[X,initial_y,x_info] = fixedx_resolve_x_path(dgp,protocol.x_mode, ...
    protocol.x_path_id,mc_id,cfg);
[innovations,residual_indices,residual_info] = ...
    fixedx_bootstrap_residuals(dgp,protocol.block_id,mc_id,cfg);
[y,signal] = fixedx_recurse_arfirst( ...
    dgp,X,innovations,protocol.kappa,initial_y);

diagnostics = residual_info;
diagnostics.x_mode = x_info.x_mode;
diagnostics.x_path_id = x_info.x_path_id;
diagnostics.x_seed = x_info.x_seed;
diagnostics.x_start = x_info.x_start;
diagnostics.x_end = x_info.x_end;
diagnostics.initial_y = initial_y;
diagnostics.x_master_checksum = x_info.x_master_checksum;
diagnostics.kappa = protocol.kappa;
diagnostics.realized_paper_snr = fixedx_paper_snr( ...
    signal,innovations,"pooled");
diagnostics.residual_index_checksum = [sum(residual_indices), ...
    sum(double(residual_indices).^2)];
diagnostics.simulator_calls = 1;
end
