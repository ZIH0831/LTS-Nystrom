function [X_use,y_use,seed_mc,dgp_info,input_hash] = shared_generate_sim_data( ...
        mc,master_seed,T_new,X_ref,q,R2_target,sigma_eps,p_best,Y_init,dgp,mc_id)
%SHARED_GENERATE_SIM_DATA Load/generate one shared 1000-period AR-first path.

cfg = experiment_config();
if nargin < 11 || isempty(mc_id), mc_id = mc; end
if ~isempty(Y_init) && numel(Y_init)~=1
    error('group4_arfirst_s04:LegacyInput','Expected scalar Y_init.');
end

validateattributes(T_new,{'numeric'},{'scalar','integer','>=',2,'<=',cfg.master_length});

master = load_or_generate_master(dgp,mc_id,cfg);
rows = cfg.master_length-T_new+1:cfg.master_length;
X_raw = master.X_master(rows,:);
y_raw = master.y_master(rows);
signal = master.signal_master(rows);
innovations = master.innovation_master(rows);

sx = std(X_raw,0,1); sx(~isfinite(sx)|sx==0)=1;
X_standardized = (X_raw-mean(X_raw,1))./sx;
sy = std(y_raw,0);
assert(isfinite(sy)&&sy>0,'Generated response has invalid scale.');
y_scaled = y_raw/sy;
X_use = atan([X_standardized(2:end,:),y_scaled(1:end-1)]);
y_use = y_scaled(2:end);

seed_mc = master.generation.residual_seed;
sample_snr = fixedx_paper_snr(signal,innovations,"pooled");
vf=var(signal,1); ve=var(innovations,1); vy=var(signal+innovations,1);
covse=mean((signal-mean(signal)).*(innovations-mean(innovations)));
dgp_info = [mc,mc_id,seed_mc,master.generation.x_start,R2_target, ...
    sample_snr,1-ve/vy,vf,ve,covse,dgp.kappa, ...
    master.generation.block_circular];
input_hash = shared_hash_array(X_use,y_use);
end

function master = load_or_generate_master(dgp,mc_id,cfg)
if ~isfolder(cfg.master_cache_root), mkdir(cfg.master_cache_root); end
cache_file = fullfile(cfg.master_cache_root,sprintf('mc_%08d.mat',mc_id));
signature = dgp.protocol_signature+"|mc="+mc_id;
if isfile(cache_file)
    raw=load(cache_file,'master','signature_saved');
    if isfield(raw,'master') && isfield(raw,'signature_saved') && ...
            string(raw.signature_saved)==signature
        master=raw.master; return
    end
end
protocol=cfg.branch; protocol.kappa=dgp.kappa;
[X,y,s,e,generation] = simulate_fixedx_calibrated_dgp( ...
    dgp,protocol,mc_id,cfg);
master=struct('X_master',X,'y_master',y,'signal_master',s, ...
    'innovation_master',e,'generation',generation,'mc_id',mc_id);
signature_saved=signature; %#ok<NASGU>
tmp=[tempname(cfg.master_cache_root),'.mat'];
save(tmp,'master','signature_saved','-v7.3');
movefile(tmp,cache_file,'f');
end
