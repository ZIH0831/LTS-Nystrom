function [T_summary, T_detail, summary_file, detail_file] = shared_export_grid_result( ...
        output_dir, file_tag, mse_mc, r2_mc, r2_step2_mc, sr_mc, ...
        Plist, lamlist, dgp_mc, input_hashes, meta)
%SHARED_EXPORT_GRID_RESULT Replace one complete summary/detail workbook pair.

    T_summary = shared_summarize_grid( ...
        mse_mc, r2_mc, r2_step2_mc, sr_mc, Plist, lamlist);
    T_detail = shared_mc_detail_table( ...
        mse_mc, r2_mc, r2_step2_mc, sr_mc, Plist, lamlist);
    [T_detail, T_dgp, T_parameters] = add_metadata( ...
        T_detail, dgp_mc, input_hashes, meta);

    summary_file = fullfile(output_dir, ['MC_OOS_summary-', char(file_tag), '.xlsx']);
    detail_file = fullfile(output_dir, ['MC_OOS_detail-', char(file_tag), '.xlsx']);
    writetable(T_summary, summary_file, 'Sheet', 'OOS', 'WriteMode', 'replacefile');
    writetable(T_dgp, summary_file, 'Sheet', 'DGP', 'WriteMode', 'overwritesheet');
    writetable(T_parameters, summary_file, 'Sheet', 'Parameters', 'WriteMode', 'overwritesheet');
    writetable(T_detail, detail_file, 'Sheet', 'MC_detail', 'WriteMode', 'replacefile');
    writetable(T_parameters, detail_file, 'Sheet', 'Parameters', 'WriteMode', 'overwritesheet');
    fprintf('Replaced summary/detail: %s\n', file_tag);
end

function [T_detail, T_dgp, T_parameters] = add_metadata(T_detail, dgp_mc, input_hashes, meta)
    [nMC, width_dgp] = size(dgp_mc);
    if width_dgp ~= 12 || any(~isfinite(dgp_mc), 'all') || ...
            ~isequal(dgp_mc(:,1), (1:nMC)')
        error('shared_export_grid_result:InvalidDGP', ...
            'DGP diagnostics must be finite nMC-by-12 rows in local MC order.');
    end
    input_hashes = string(input_hashes(:));
    if numel(input_hashes) ~= nMC || any(strlength(input_hashes) ~= 64)
        error('shared_export_grid_result:InvalidHash', ...
            'Expected one SHA-256 input hash per MC.');
    end
    names = {'mc','mc_id','residual_seed','X_start','R2_target', ...
        'paper_SNR','predictive_R2','signal_variance','innovation_variance', ...
        'signal_innovation_cov','kappa','block_length'};
    T_dgp = array2table(dgp_mc, 'VariableNames', names);
    T_dgp.input_hash = input_hashes;

    row = T_detail.mc;
    T_detail.mc_id = T_dgp.mc_id(row);
    T_detail.seed_mc = T_dgp.residual_seed(row);
    T_detail.input_hash = T_dgp.input_hash(row);
    T_detail.method = repmat(string(meta.method), height(T_detail), 1);
    T_detail.phase = repmat(string(meta.phase), height(T_detail), 1);
    T_detail.q = repmat(meta.q, height(T_detail), 1);
    T_detail.R2_target = repmat(meta.R2_target, height(T_detail), 1);
    T_detail.sigma_eps = repmat(meta.sigma_eps, height(T_detail), 1);
    T_detail.T_new = repmat(meta.T_new, height(T_detail), 1);
    T_detail.trnwin = repmat(meta.trnwin, height(T_detail), 1);
    T_detail.stride = repmat(meta.stride, height(T_detail), 1);
    T_detail.dgp_name = repmat(string(meta.dgp_name), height(T_detail), 1);
    T_detail.residual_sampling = repmat(string(meta.residual_sampling), height(T_detail), 1);
    T_detail.global_mode = repmat(string(meta.global_mode), height(T_detail), 1);
    T_detail = add_model_fields(T_detail, meta);
    T_detail = movevars(T_detail, ...
        {'mc_id','seed_mc','input_hash','method','phase'}, 'After', 'mc');
    T_parameters = shared_metadata_table(meta);
end

function T = add_model_fields(T, meta)
    fields = fieldnames(meta);
    for k = 1:numel(fields)
        name = fields{k};
        if ~startsWith(name, 'model_'), continue; end
        value = meta.(name);
        if isnumeric(value) && isscalar(value)
            T.(name) = repmat(value, height(T), 1);
        else
            T.(name) = repmat(string(mat2str(value)), height(T), 1);
        end
    end
end
