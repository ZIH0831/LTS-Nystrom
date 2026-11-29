function [mse_mat, r2_mat, r2_step2_mat, sr_mat] = shared_calc_oos_metrics(Yprd, oos_loc, y_true)
%CV_CALC_OOS_METRICS  Calculate OOS MSE, standard R2, step2 R2, and SR.

    [~, nP, nL] = size(Yprd);
    mse_mat = nan(nP, nL);
    r2_mat  = nan(nP, nL);
    r2_step2_mat = nan(nP, nL);
    sr_mat  = nan(nP, nL);

    for p_idx = 1:nP
        for l_idx = 1:nL
            yhat = squeeze(Yprd(oos_loc, p_idx, l_idx));
            [mse_mat(p_idx, l_idx), r2_mat(p_idx, l_idx), ...
                r2_step2_mat(p_idx, l_idx), sr_mat(p_idx, l_idx)] = ...
                shared_calc_vector_oos_metrics(yhat, y_true);
        end
    end
end
