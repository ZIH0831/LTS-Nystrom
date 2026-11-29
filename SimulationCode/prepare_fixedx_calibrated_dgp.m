function dgp = prepare_fixedx_calibrated_dgp(cfg)
%PREPARE_FIXEDX_CALIBRATED_DGP Fit AR first, then X, on all GY observations.

assert(isfile(cfg.data_file),'Missing real-data file: %s',cfg.data_file);
assert(isfolder(cfg.case_root),'Missing CASE code directory: %s',cfg.case_root);
addpath(cfg.case_root);

raw = load(cfg.data_file,'X','Y');
X = double(raw.X);
Y = double(raw.Y(:));
old_order = {'dfy','infl','svar','de','lty','tms','tbl','dfr', ...
    'dp','dy','ltr','ep','bm','ntis'};
new_order = {'ltr','dfr','infl','ep','dp','bm','tms', ...
    'dy','de','lty','dfy','svar','tbl','ntis'};
[found,reorder] = ismember(new_order,old_order);
assert(all(found),'The expected predictor names are not available.');
X = X(:,reorder);
X(:,[5,6,13]) = [];
feature_names = ["ltr","dfr","infl","ep","tms","dy","de", ...
    "lty","dfy","svar","ntis"];

valid = all(isfinite(X),2) & isfinite(Y);
X = X(valid,:);
Y = Y(valid);
X_raw = X(2:end,:);
Y_lag = Y(1:end-1);
Y_current = Y(2:end);
assert(numel(Y_current) >= cfg.master_length, ...
    'At least master_length+1 valid real observations are required.');

% Standardize X once with the entire aligned real sample.
X_mean = mean(X_raw,1);
X_std = std(X_raw,0,1);
X_std(~isfinite(X_std) | X_std == 0) = 1;
X_aligned = (X_raw-X_mean)./X_std;

% Step 1: AR-only coefficient. This is the rho used by every simulation.
ar_design = [ones(numel(Y_current),1),Y_lag];
ar_coefficients = ar_design\Y_current;
rho = ar_coefficients(2);

% Step 2: hold rho fixed and estimate alpha and beta on the full sample.
quasi_y = Y_current-rho*Y_lag;
x_design = [ones(numel(quasi_y),1),X_aligned];
x_coefficients = x_design\quasi_y;
alpha = x_coefficients(1);
beta_x = x_coefficients(2:end);
fitted_arfirst = alpha+X_aligned*beta_x+rho*Y_lag;
residuals_raw = Y_current-fitted_arfirst;
residuals = residuals_raw-mean(residuals_raw);

% Joint ARX is retained only as a diagnostic and never enters generation.
joint_design = [ones(numel(Y_current),1),X_aligned,Y_lag];
joint_coefficients = joint_design\Y_current;
joint_fitted = joint_design*joint_coefficients;

residual_lengths = opt_block_length_REV_dec07(residuals);
joint_lengths = opt_block_length_REV_dec07([residuals,residuals.^2]);
assert(all(isfinite(residual_lengths),'all') && ...
    all(isfinite(joint_lengths),'all'),'Invalid CASE block length.');
residual_lengths = max(1,round(residual_lengths(:,1)));
robust_lengths = max(1,round(max(joint_lengths,[],2)));

n_aligned = size(X_aligned,1);
max_start = n_aligned-cfg.master_length+1;
assert(max_start >= 1,'The aligned X sample cannot supply a 1000-period path.');
stream = RandStream('mt19937ar','Seed',cfg.x_path_seed);
starts = [1,max_start,randi(stream,max_start)];
path_ids = ["front","back","fixed_random"];
paths = repmat(struct('id',"",'start_index',NaN,'end_index',NaN, ...
    'initial_y',NaN,'x_checksum',[]),numel(path_ids),1);
for i = 1:numel(paths)
    rows = starts(i):(starts(i)+cfg.master_length-1);
    paths(i).id = path_ids(i);
    paths(i).start_index = starts(i);
    paths(i).end_index = rows(end);
    paths(i).initial_y = Y_lag(starts(i));
    path_x = X_aligned(rows,:);
    paths(i).x_checksum = [sum(path_x,'all'),sum(path_x.^2,'all')];
end

x_component = X_aligned*joint_coefficients(2:end-1);
lag_component = joint_coefficients(end)*Y_lag;
component_covariance = cov(x_component,lag_component,1);
component_correlation = corrcoef(x_component,lag_component);

dgp = struct();
dgp.version = cfg.cache_version;
dgp.coefficient_version = cfg.coefficient_version;
dgp.snr_version = cfg.snr_version;
dgp.regression_spec = "AR-only rho; fixed-rho full-sample OLS for alpha and beta";
dgp.feature_names = feature_names;
dgp.X_mean = X_mean;
dgp.X_std = X_std;
dgp.X_aligned = X_aligned;
dgp.Y_lag_aligned = Y_lag;
dgp.Y_current_aligned = Y_current;
dgp.mu_y = mean(Y_current);
dgp.ar_intercept = ar_coefficients(1);
dgp.rho = rho;
dgp.alpha = alpha;
dgp.beta_x = beta_x;
dgp.ar_coefficients = ar_coefficients;
dgp.x_coefficients = x_coefficients;
dgp.fitted_arfirst = fitted_arfirst;
dgp.residuals_raw = residuals_raw;
dgp.residuals = residuals;
dgp.arfirst_R2 = conventional_r2(Y_current,fitted_arfirst);
dgp.ar_only_R2 = conventional_r2(Y_current,ar_design*ar_coefficients);
dgp.joint_arx_coefficients = joint_coefficients;
dgp.joint_phi = joint_coefficients(end);
dgp.joint_arx_R2 = conventional_r2(Y_current,joint_fitted);
dgp.joint_design_condition = cond(joint_design);
dgp.joint_x_lag_component_covariance = component_covariance(1,2);
dgp.joint_x_lag_component_correlation = component_correlation(1,2);
dgp.block_lengths_block1 = residual_lengths;
dgp.block_lengths_block54 = robust_lengths;
dgp.paths = paths;
dgp.max_x_start = max_start;
dgp.master_length = cfg.master_length;
dgp.calibrations = repmat(calibration_template(),0,1);
dgp.calibration_curves = repmat(curve_template(),0,1);
dgp.base_signature = make_base_signature(dgp,cfg);
end

function value = conventional_r2(y,fitted)
value = 1-sum((y-fitted).^2)/sum((y-mean(y)).^2);
end

function row = calibration_template()
row = struct('x_mode',"",'path_id',"",'block_id',"",'signal_id',"", ...
    'target_r2',NaN,'kappa',NaN,'root_count',NaN, ...
    'calibration_pooled_r2',NaN,'validation_pooled_r2',NaN, ...
    'validation_path_mean_r2',NaN,'validation_path_sd_r2',NaN, ...
    'validation_mean_r2_n500',NaN,'validation_mean_r2_n250',NaN, ...
    'passed',false);
end

function row = curve_template()
row = struct('x_mode',"",'path_id',"",'block_id',"", ...
    'kappa_grid',[],'pooled_r2_grid',[]);
end

function signature = make_base_signature(dgp,cfg)
values = [dgp.ar_coefficients(:);dgp.x_coefficients(:); ...
    dgp.joint_arx_coefficients(:);dgp.block_lengths_block1(:); ...
    dgp.block_lengths_block54(:);[dgp.paths.start_index]'; ...
    [dgp.paths.end_index]';[dgp.paths.initial_y]';dgp.mu_y; ...
    size(dgp.X_aligned,1);size(dgp.X_aligned,2); ...
    sum(dgp.X_aligned,'all');sum(dgp.X_aligned.^2,'all'); ...
    sum(dgp.residuals);sum(dgp.residuals.^2); ...
    cfg.master_length;cfg.x_path_seed;cfg.redraw_seed_offset; ...
    cfg.residual_seed_offset];
signature = cfg.cache_version+"|coef="+cfg.coefficient_version+ ...
    "|snr="+cfg.snr_version+"|transform="+cfg.transform_version+ ...
    "|values="+strjoin(compose('%.12g',values'),',');
end
