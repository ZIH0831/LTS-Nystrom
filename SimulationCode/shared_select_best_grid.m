function best = shared_select_best_grid(T_summary)
%SHARED_SELECT_BEST_GRID Select by pilot MSE only; deterministic tie-breaking.

    required = {'P','lambda','MSE_mean'};
    if ~all(ismember(required, T_summary.Properties.VariableNames))
        error('shared_select_best_grid:MissingColumns', ...
            'Pilot summary must contain P, lambda, and MSE_mean.');
    end
    valid = isfinite(T_summary.MSE_mean) & isfinite(T_summary.P) & ...
        isfinite(T_summary.lambda) & T_summary.lambda > 0;
    candidates = T_summary(valid, :);
    if isempty(candidates)
        error('shared_select_best_grid:NoCandidate', 'No finite pilot MSE candidate.');
    end
    candidates = sortrows(candidates, {'MSE_mean','P','lambda'}, ...
        {'ascend','ascend','descend'});
    best = candidates(1, :);
end
