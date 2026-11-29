function protocol = shared_validate_protocol( ...
        nMC_select,pilot_mc_ids,nMC,evaluation_mc_ids, ...
        q,R2_target_list,sigma_eps_list,T_new_list,trnwin_list, ...
        stride_list,log_lamlist,master_seed)
%SHARED_VALIDATE_PROTOCOL Prepare output paths without locking experiment parameters.

cfg=experiment_config();
protocol.root=cfg.root;
protocol.result_root=cfg.results_root;
protocol.pilot_dir=cfg.pilot_dir;
protocol.evaluation_dir=cfg.evaluation_dir;
dirs={cfg.results_root,cfg.pilot_dir,cfg.evaluation_dir,cfg.cache_root, ...
    cfg.master_cache_root};
for i=1:numel(dirs), if ~isfolder(dirs{i}), mkdir(dirs{i}); end, end
end
