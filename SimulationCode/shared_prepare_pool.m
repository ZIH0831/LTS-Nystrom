function use_parallel = shared_prepare_pool(requested, num_workers)
%SHARED_PREPARE_POOL Create/reuse a process pool, with a serial fallback.

    use_parallel = logical(requested) && license('test', 'Distrib_Computing_Toolbox');
    if requested && ~use_parallel
        warning('significant_combo2:NoParallelLicense', ...
            'Parallel Computing Toolbox is unavailable; using serial loops.');
        return;
    end
    if ~use_parallel
        return;
    end
    if ~isempty(num_workers)
        validateattributes(num_workers, {'numeric'}, {'scalar','integer','positive'});
    end
    pool = gcp('nocreate');
    if ~isempty(pool) && isa(pool, 'parallel.ThreadPool')
        delete(pool);
        pool = [];
    end
    if isempty(pool)
        if isempty(num_workers)
            parpool('Processes');
        else
            parpool('Processes', num_workers);
        end
    elseif ~isempty(num_workers) && pool.NumWorkers ~= num_workers
        warning('significant_combo2:ExistingPoolSize', ...
            'Reusing existing process pool with %d workers (requested %d).', ...
            pool.NumWorkers, num_workers);
    end
end
