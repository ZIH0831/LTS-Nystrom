function [dgp,output_dir] = shared_configure_aligned_residual( ...
        base,R2_target,q,sigma_eps,master_seed,output_dir)
%SHARED_CONFIGURE_ALIGNED_RESIDUAL Calibrate and lock the winning AR-first DGP.

cfg = experiment_config();
if nargin < 6 || isempty(output_dir), output_dir = cfg.results_root; end
if ~isfolder(output_dir), mkdir(output_dir); end

cache_kappa = cfg.expected_kappa;
if ~isempty(cfg.kappa_override), cache_kappa = double(cfg.kappa_override); end

calibration_file = fullfile(output_dir,'prepared_arfirst_kappa_snr_dgp.mat');
if isfile(calibration_file)
    previous=load(calibration_file,'dgp');
    if isfield(previous,'dgp') && ...
            string(previous.dgp.base_signature)==string(base.base_signature) && ...
            isfield(previous.dgp,'kappa') && ...
            abs(previous.dgp.kappa-cache_kappa)<=cfg.expected_kappa_tolerance
        dgp=previous.dgp;
        fprintf('Reused AR-first calibration: rho=%.9f, kappa=%.7f.\n', ...
            dgp.rho,dgp.kappa);
        return
    end
end

dgp = base;
if isempty(cfg.kappa_override)
    dgp = calibrate_fixedx_dgp(dgp,cfg.branch,cfg);
    loc = string({dgp.calibrations.x_mode}) == cfg.branch.x_mode & ...
        string({dgp.calibrations.path_id}) == cfg.branch.x_path_id & ...
        string({dgp.calibrations.block_id}) == cfg.branch.block_id & ...
        string({dgp.calibrations.signal_id}) == cfg.signal_id;
    assert(sum(loc)==1,'Expected exactly one winning DGP calibration.');
    kappa = dgp.calibrations(loc).kappa;
else
    kappa = double(cfg.kappa_override);
end
dgp.kappa = kappa;
dgp.R2_target = R2_target;
dgp.q = q;
dgp.sigma_eps = sigma_eps;
dgp.master_seed = master_seed;
dgp.branch = cfg.branch;
dgp.protocol_signature = dgp.base_signature+ ...
    "|branch="+cfg.branch.id+"|signal="+cfg.signal_id+ ...
    "|target=.05|kappa="+compose('%.12g',kappa);

temporary_file = [tempname(output_dir),'.mat'];
save(temporary_file,'dgp','-v7.3');
movefile(temporary_file,calibration_file,'f');
fprintf('AR-first paper-SNR DGP: rho=%.9f, kappa=%.7f, branch=%s.\n', ...
    dgp.rho,dgp.kappa,cfg.branch.id);
end
