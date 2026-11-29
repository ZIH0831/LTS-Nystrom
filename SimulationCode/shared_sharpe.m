function sr = shared_sharpe(x)
%CALC_SHARPE  Sharpe-style diagnostic with explicit finite-value filtering.
% SR is calculated by MATLAB's sharpe() on finite values of yhat .* y_true.

    x = x(:);
    x = x(isfinite(x));
    if isempty(x)
        sr = NaN;
        return;
    end

    x_std = std(x, 0);
    if x_std == 0 || ~isfinite(x_std)
        sr = NaN;
        return;
    end

    sr = sharpe(x, 0);
end
