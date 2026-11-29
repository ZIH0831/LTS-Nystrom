function [X,initial_y,info] = fixedx_resolve_x_path( ...
    dgp,x_mode,path_id,mc_id,cfg)
%FIXEDX_RESOLVE_X_PATH Resolve the one 1000-period X path for an MC id.

x_mode = string(x_mode);
path_id = string(path_id);
if x_mode == "fixed"
    loc = find(string({dgp.paths.id}) == path_id,1);
    assert(~isempty(loc),'Unknown fixed X path: %s',path_id);
    start_index = dgp.paths(loc).start_index;
    seed = NaN;
elseif x_mode == "redraw"
    seed = bounded_seed(cfg.redraw_seed_offset+double(mc_id)*100003);
    stream = RandStream('mt19937ar','Seed',seed);
    start_index = randi(stream,dgp.max_x_start);
else
    error('fixedx_calibrated:XMode','Unknown X sampling mode: %s',x_mode);
end
rows = start_index:(start_index+cfg.master_length-1);
X = dgp.X_aligned(rows,:);
initial_y = dgp.Y_lag_aligned(start_index);
info = struct('x_mode',x_mode,'x_path_id',path_id,'x_seed',seed, ...
    'x_start',start_index,'x_end',rows(end),'initial_y',initial_y, ...
    'x_master_checksum',[sum(X,'all'),sum(X.^2,'all')]);
end

function seed = bounded_seed(value)
seed = double(mod(uint64(value),uint64(2^32-2))+1);
end
