function [innovations,residual_indices,diagnostics] = ...
    fixedx_bootstrap_residuals(dgp,block_id,mc_id,cfg)
%FIXEDX_BOOTSTRAP_RESIDUALS Draw one reproducible circular-block path.

[block_lengths,block_code] = block_parameters(dgp,string(block_id));
seed = bounded_seed(cfg.residual_seed_offset+mc_id+100000*block_code);
stream = RandStream('mt19937ar','Seed',seed);
[~,residual_indices] = scboot(dgp.residuals,cfg.master_length, ...
    block_lengths,stream);
innovations = dgp.residuals(residual_indices);
% The fitted pool is centered once, and every bootstrap path is centered
% again so that kappa alone controls the paper-style signal/noise ratio.
innovations = innovations-mean(innovations,1);
diagnostics = struct('residual_seed',seed, ...
    'block_stationary',block_lengths(1), ...
    'block_circular',block_lengths(2), ...
    'residual_index_checksum',[sum(residual_indices), ...
    sum(double(residual_indices).^2)], ...
    'innovation_mean',mean(innovations,1));
end

function [block_lengths,block_code] = block_parameters(dgp,block_id)
if block_id == "block54"
    block_lengths = dgp.block_lengths_block54;
    block_code = 54;
elseif block_id == "block1"
    block_lengths = dgp.block_lengths_block1;
    block_code = 1;
else
    error('fixedx_calibrated:BlockRule','Unknown block: %s',block_id);
end
end

function seed = bounded_seed(value)
seed = double(mod(uint64(value),uint64(2^32-2))+1);
end
