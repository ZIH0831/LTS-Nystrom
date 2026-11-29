clear all
clc

%**************************************************************************
% Parameters Setting
%**************************************************************************

% gamma in Random Fourier Features
gamma = 2;

trnwin_list =[60,120] ; 

% number of simulations 
nSim = 200;

% Standardization = True
stdize = 1;
% Forecast index.

index_list = ["GY"];
M_list = [1,2];

%**************************************************************************
% Evaluate the saved simulation results.
%**************************************************************************
for d = 1:length(index_list)
    index = index_list{d};
    for trnwin = trnwin_list
        for M = M_list
            rffexhibits_function(gamma, trnwin,stdize,nSim,M,index);
        end
    end
end

toc
