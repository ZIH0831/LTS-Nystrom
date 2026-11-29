function [K] = KernelMetric(X, Y, kernel)
%KERNELMETRIC Equally weighted Gaussian mixture used for prediction.

if ~strcmp(kernel, "RBF")
    error('KernelMetric:Kernel', 'Only the RBF kernel is supported.');
end
gamma_values = [0.1 ,0.5, 1, 2, 4, 8, 16];
[Xn,~] = size(X);
[Ym,~] = size(Y);
K = zeros(Xn,Ym);
for g = 1:length(gamma_values)
    gamma = gamma_values(g);
    D_sample=pdist2(X, Y, 'euclidean');
    K_gamma = exp(-D_sample.^2/ (2 * gamma));
    K = K + K_gamma;
end
K = K / length(gamma_values);
end
