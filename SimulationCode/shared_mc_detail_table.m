function T_detail = shared_mc_detail_table(mse_mc, r2_mc, r2_step2_mc, sr_mc, Plist, lamlist)
%SHARED_MC_DETAIL_TABLE Convert per-MC metric arrays into a long table.
%
% Each row corresponds to one (mc, P, lambda) combination. The input
% arrays must have dimensions nMC x nP x nL.

    arrays = {mse_mc, r2_mc, r2_step2_mc, sr_mc};
    array_names = {'MSE', 'R2', 'R2_step2', 'SR'};

    nMC = size(mse_mc, 1);
    nP = size(mse_mc, 2);
    nL = size(mse_mc, 3);

    same_dimensions = @(A) size(A, 1) == nMC && ...
        size(A, 2) == nP && size(A, 3) == nL;
    if ~same_dimensions(r2_mc) || ...
            ~same_dimensions(r2_step2_mc) || ...
            ~same_dimensions(sr_mc)
        error('shared_mc_detail_table:DimensionMismatch', ...
            '所有逐次指标数组必须具有相同的 nMC x nP x nL 尺寸。');
    end

    if numel(Plist) ~= nP || numel(lamlist) ~= nL
        error('shared_mc_detail_table:GridMismatch', ...
            'Plist 和 lamlist 的长度必须与指标数组的 P/lambda 维度一致。');
    end

    [MC, P_IDX, L_IDX] = ndgrid(1:nMC, 1:nP, 1:nL);
    mc_col = MC(:);
    P_col = Plist(P_IDX(:));
    lambda_col = lamlist(L_IDX(:));

    data_cols = cell(1, numel(arrays));
    for k = 1:numel(arrays)
        data_cols{k} = arrays{k}(:);
    end

    T_detail = table(mc_col, P_col(:), lambda_col(:), ...
        data_cols{1}, data_cols{2}, data_cols{3}, data_cols{4}, ...
        'VariableNames', [{'mc', 'P', 'lambda'}, array_names]);
end
