function value = fixedx_paper_snr(signal,innovations,aggregation)
%FIXEDX_PAPER_SNR Paper R2 = ||M1 s||^2 / ||M1(s+e)||^2.

if nargin < 3
    aggregation = "pooled";
end
assert(isequal(size(signal),size(innovations)), ...
    'Signal and innovation arrays must have identical dimensions.');
centered_signal = signal-mean(signal,1);
centered_total = signal+innovations-mean(signal+innovations,1);
numerator = sum(centered_signal.^2,1);
denominator = sum(centered_total.^2,1);
assert(all(denominator > 0),'Paper-SNR denominator must be positive.');
if string(aggregation) == "pooled"
    value = sum(numerator,'all')/sum(denominator,'all');
elseif string(aggregation) == "columns"
    value = numerator./denominator;
else
    error('fixedx_calibrated:SNRAggregation', ...
        'Unknown paper-SNR aggregation: %s',aggregation);
end
end
