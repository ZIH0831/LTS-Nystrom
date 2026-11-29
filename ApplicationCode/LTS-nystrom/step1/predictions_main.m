clear
tic

% Rolling training-window lengths.
trnwin_list = [60,120];

% Number of random repetitions.
nSim = 1;

% Enable volatility standardization.
stdize = 1;

% Gaussian mixture kernel and fixed sampling method.
kernel_list = ["RBF"];
sampling_method = 'LTS';
Time_sampling_stride_list = [2];

% Forecast the U.S. equity premium.
index_list = ["GY"];

for d = 1:length(index_list)
    index = index_list{d};
    for i = 1:length(kernel_list)
        kernel = kernel_list{i};
        for Time_sampling_stride = Time_sampling_stride_list
            for trnwin = trnwin_list
                for random_seed = 1:nSim
                    trynystrom_function_for_each_sim_KRR(trnwin, random_seed, stdize,kernel,sampling_method,index,Time_sampling_stride);
                end
            end
        end
    end
end

toc
