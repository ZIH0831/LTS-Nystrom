function cfg = experiment_config()
%EXPERIMENT_CONFIG Locked defaults for the standalone S04 AR-first package.
%
% Scientific defaults reproduce the winning exploratory configuration.
% Change values here only when intentionally defining a new experiment.

root = fileparts(mfilename('fullpath'));
cfg.root = root;
cfg.data_file = fullfile(root,'GYdata.mat');
cfg.case_root = fullfile(root,'CASEdatacode');
cfg.result_name = 'results_group4_arfirst_s04';
cfg.results_root = fullfile(root,cfg.result_name);
cfg.pilot_dir = fullfile(cfg.results_root,'pilot');
cfg.evaluation_dir = fullfile(cfg.results_root,'evaluation');
cfg.cache_root = fullfile(cfg.results_root,'cache');
cfg.master_cache_root = fullfile(cfg.cache_root,'master');
cfg.dgp_file = fullfile(cfg.results_root,'prepared_arfirst_kappa_snr_dgp.mat');

% Formal Monte Carlo design. There is deliberately no confirmation set.
cfg.nMC_select = 20;
cfg.pilot_ids = 10001:10020;
cfg.nMC = 100;
cfg.evaluation_ids = 20001:20100;
cfg.confirmation_ids = [];
cfg.num_workers = 50;
cfg.use_parallel = true;

% Winning S04 scenario and common prediction protocol.
cfg.target_r2 = 0.05;
cfg.signal_id = "r2_005";
cfg.n_list = [250,500];
cfg.trnwin_list = [60,120];
cfg.P_by_trnwin = [10,15,20,30;20,30,40,60];
cfg.stride = 2;
cfg.log_lamlist = -6:1:3;
cfg.lamlist = 10.^cfg.log_lamlist;
cfg.prediction_gammas = [0.1,0.5,1,2,4,8,16];
cfg.random_repetitions = 50;
cfg.random_seed_offset = 900000000;

% Winning Global selector.
cfg.selector_normalization = "zscore";
cfg.leverage_kernel = "fixed";
cfg.leverage_gamma = 24;
cfg.leverage_regularization = "sqrt_m";
cfg.penalty_power = 2;

% AR-first / paper-SNR DGP.
cfg.cache_version = "arfirst-paper-snr-pooled-master1000-natural-first-v4";
cfg.coefficient_version = "full-sample-ar-first-rho-then-x-v1";
cfg.snr_version = "paper-M1-signal-over-signal-plus-error-pooled-v1";
cfg.transform_version = "tail-slice-segment-zscore-y-scale-lag-atan-v1";
cfg.master_length = 1000;
cfg.x_mode = "fixed";
cfg.x_path_id = "back";
cfg.block_id = "block54";
cfg.x_path_seed = 314159;
cfg.redraw_seed_offset = 500000000;
cfg.residual_seed_offset = 700000000;
cfg.calibration_ids = 30001:30100;
cfg.validation_ids = 31001:31100;
cfg.signal_ids = cfg.signal_id;
cfg.signal_targets = cfg.target_r2;
cfg.snr_grid_points = 161;
cfg.snr_calibration_tolerance = 1e-4;
cfg.snr_validation_tolerance = 0.015;
cfg.kappa_initial_max = 2;
cfg.kappa_stability_limit = 0.98;
cfg.kappa_max_iterations = 80;
cfg.expected_kappa = 1.3171875;
cfg.expected_kappa_tolerance = 1e-12;
cfg.kappa_override = []; % Set only for an explicitly documented sensitivity run.

% Reproduction audit: one fixed pilot MC, covering all four (N,T) cells.
cfg.audit_pilot_ids = 10001;
cfg.audit_evaluation_ids = [];
cfg.audit_tolerance = 1e-12;
cfg.reference_root = fullfile(root,'reproduction_reference');

cfg.branch = struct('id',"B01_fixed_back_block54",'priority',1, ...
    'x_mode',cfg.x_mode,'x_path_id',cfg.x_path_id,'block_id',cfg.block_id);
end
