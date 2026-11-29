clear all
clc

%**************************************************************************
% Parameters Setting
%**************************************************************************
trnwin_list =[60,120] ; 

M_list = [2];

% number of simulations 
nSim = 1;

% Standardization = True
stdize = 1;

index_list = ["GY"];

%**************************************************************************
% Evaluate the saved simulation results.
%**************************************************************************
for d = 1:length(index_list)
    index = index_list{d};
    for trnwin = trnwin_list
        for M  = M_list
            rffexhibits_function(trnwin, stdize,M,nSim,index);
        end
    end
end

toc
