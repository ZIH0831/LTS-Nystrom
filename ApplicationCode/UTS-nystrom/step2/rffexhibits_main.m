clear all
clc

% Number of bandwidths in the Gaussian mixture kernel.
gamma_list = [7];
trnwin_list = [60,120];

% Number of random repetitions.
nSim = 50;

% Enable volatility standardization.
stdize = 1;

kernel_list = ["RBF"];
sampling_method = 'UTS';
Time_sampling_stride_list = [2];
index_list = ["GY"];

% M = 1 evaluates individual forecasts; M = 2 evaluates ensemble forecasts.
M_list = [1,2];

for d = 1:length(index_list)
    index = index_list{d};
    for i = 1:length(kernel_list)
        kernel = kernel_list{i};
        for gamma = gamma_list
            for Time_sampling_stride = Time_sampling_stride_list
                for trnwin = trnwin_list
                    for M = M_list
                        rffexhibits_function(gamma, trnwin, stdize,nSim,M,kernel,sampling_method,index,Time_sampling_stride);
                    end
                end
            end
        end
    end
end

toc
