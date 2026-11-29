clear
tic

%**************************************************************************
% Parameters Setting
%**************************************************************************

% training window list
trnwin_list = [60,120];

% number of simulations
nSim =200;

% Standardization = True
stdize = 1;

% Forecast index.
index_list = ["GY"];
  

%**************************************************************************
% Run predictions for the configured random seeds.
% Note: Parallelization or HPC can be used to expedite the for loop
%**************************************************************************
parpool(5)
for d = 1:length(index_list)
    index = index_list{d};
    for trnwin = trnwin_list
        parfor random_seed = 1:nSim
            % Each loop costs around 200 seconds
            tryrff_function_for_each_sim(trnwin, random_seed, stdize,index);
        end
    end
end

