function inxs = time_series_sampling_adaptive(X, P, stride,s)
    N = size(X,1);
    rng(s)
   max_start = N - (P - 1) * stride;
    if max_start < 1
        error('超出范围，无法进行间隔 %d 采样 %d 个',stride,P);
    end
    start_idx = randi([1, max_start]);
    inxs = start_idx:stride:(start_idx + (P - 1) * stride);

end
