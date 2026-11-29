function inxs = time_series_sampling_adaptive_new_global(X, P, stride)
    N = size(X,1);

    % Select the starting index with the largest leverage score.
    max_start = N - (P - 1) * stride;
    X_sub = X(1:max_start, :);
    start_idx = leverage_scores_global(X_sub,1);
    if max_start < 1
        error('超出范围，无法进行间隔 %d 采样 %d 个',stride,P);
    end
    inxs = start_idx:stride:(start_idx + (P - 1) * stride);
end
