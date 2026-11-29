function T_out = shared_summarize_grid(mse_mc, r2_mc, r2_step2_mc, sr_mc, Plist, lamlist)
%CV_SUMMARIZE_GRID  Summarize nMC x nP x nL metric arrays into an OOS table.

    mse_mean = squeeze(mean(mse_mc, 1, "omitnan"));
    mse_std  = squeeze(std(mse_mc,  0, 1, "omitnan"));
    r2_mean  = squeeze(mean(r2_mc,  1, "omitnan"));
    r2_std   = squeeze(std(r2_mc,   0, 1, "omitnan"));
    r2_step2_mean = squeeze(mean(r2_step2_mc, 1, "omitnan"));
    r2_step2_std  = squeeze(std(r2_step2_mc,  0, 1, "omitnan"));
    sr_mean  = squeeze(mean(sr_mc,  1, "omitnan"));
    sr_std   = squeeze(std(sr_mc,   0, 1, "omitnan"));

    nP = length(Plist);
    nL = length(lamlist);
    [PP, LL] = ndgrid(1:nP, 1:nL);
    P_col      = Plist(PP(:));
    lambda_col = lamlist(LL(:));

    T_out = table( ...
        lambda_col(:), P_col(:), ...
        mse_mean(:), mse_std(:), ...
        r2_mean(:),  r2_std(:), ...
        r2_step2_mean(:), r2_step2_std(:), ...
        sr_mean(:), sr_std(:), ...
        sr_mean(:) * sqrt(12), sr_std(:) * sqrt(12), ...
        'VariableNames', {'lambda','P','MSE_mean','MSE_std','R2_mean','R2_std','R2_step2_mean','R2_step2_std','SR_mean','SR_std','SR_sqrt_mean','SR_sqrt_std'} );
end
