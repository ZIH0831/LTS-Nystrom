clear
tic

%**************************************************************************
% Parameters Setting
%**************************************************************************

% Training-window lengths.
trnwin_list =[60,120]; 

% Number of simulations.
nSim = 1;

% Standardization.
stdize = 1;

% Forecast index.
index_list = ["GY"];

%**************************************************************************
% Run predictions for the configured random seeds.
%**************************************************************************
nIndexWorkers = numel(index_list);
pool = gcp('nocreate');
if isempty(pool) || isa(pool,'parallel.ThreadPool') || pool.NumWorkers ~= nIndexWorkers
    if ~isempty(pool)
        delete(pool);
    end
    parpool('Processes',nIndexWorkers);
end

index_errors = cell(nIndexWorkers,1);
parfor d = 1:nIndexWorkers
    try
        index = index_list{d};
        for trnwin = trnwin_list
            for random_seed = 1:nSim
                trycatboost_function_for_each_sim(trnwin,random_seed,stdize,index);
            end
        end
    catch ME
        index_errors{d} = getReport(ME,'extended','hyperlinks','off');
    end
end

failed = find(~cellfun(@isempty,index_errors));
for k = reshape(failed,1,[])
    fprintf(2,'\n[%s failed]\n%s\n',char(index_list(k)),index_errors{k});
end
if ~isempty(failed)
    error('Step1:IndexFailures','%d index task(s) failed.',numel(failed));
end
toc
