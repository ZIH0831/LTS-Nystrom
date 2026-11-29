clear all
clc

%**************************************************************************
% Parameters Setting
%**************************************************************************

% gamma in Random Fourier Features
gamma =  2;

trnwin_list =[60,120] ; 

M_list = [1,2];

% number of simulations 
nSim = 200;

% Forecast index.
index_list = ["GY"];

% Standardization = True
stdize = 1;

%**************************************************************************
% Evaluate the saved simulation results.
%**************************************************************************
for d = 1:length(index_list)
    index = index_list{d};
    for trnwin = trnwin_list
        for M  = M_list
            rffexhibits_function(gamma, trnwin, stdize,M,nSim,index);
        end
    end
end


toc
