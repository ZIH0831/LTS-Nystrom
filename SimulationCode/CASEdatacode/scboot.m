function [id_sboot, id_cboot,b_sc] = scboot(Y, n_boot, b_sc, stream)
%SCBOOT Compute Optimal Block Length for Stationary and Circular Bootstrap
% and then given the index after bootstrap
%   Y is the return data(T by 1)
% Optional extensions: output length, PRECOMPUTED block lengths, local RNG.
% Calling scboot(Y) keeps the original CASE calculation and random draws.
% Both legacy branches use fixed-length blocks; this project uses id_cboot.
validateattributes(Y, {'numeric'}, {'vector','real','finite','nonempty'});
if nargin < 2 || isempty(n_boot)
    n_boot = length(Y);
end
validateattributes(n_boot, {'numeric'}, {'scalar','integer','positive'});
if nargin < 3 || isempty(b_sc)
    [b_sc]= opt_block_length_REV_dec07(Y(:));
end
validateattributes(b_sc, {'numeric'}, {'vector','numel',2,'real','finite','nonnegative'});
b_s = b_sc(1);b_c = b_sc(2);
b_s = round(b_s);b_s(b_s==0)=1;
b_c = round(b_c);b_c(b_c==0)=1;

T = length(Y);
% number of blocks
k_s = ceil(n_boot/b_s);
k_c = ceil(n_boot/b_c);
% starting points of these blocks
if nargin < 4 || isempty(stream)
    I_s = randi(T,k_s,1);
    I_c = randi(T,k_c,1);
else
    I_s = randi(stream,T,k_s,1);
    I_c = randi(stream,T,k_c,1);
end

I_mat_s = nan(k_s, b_s);I_mat_s(:,1)=I_s;
I_mat_c = nan(k_c, b_c);I_mat_c(:,1)=I_c;

for i = 2:b_s
    I_mat_s(:,i)=I_mat_s(:,i-1)+1;
end
for i = 2:b_c
    I_mat_c(:,i)=I_mat_c(:,i-1)+1;
end
I_mat_s = I_mat_s';
I_mat_c = I_mat_c';
id_sboot = I_mat_s(:);
id_cboot = I_mat_c(:);
% delete the additional obs
id_sboot = id_sboot(1:n_boot);
id_cboot = id_cboot(1:n_boot);
% if larger than T, then minus T
id_sboot = mod(id_sboot-1,T)+1;
id_cboot = mod(id_cboot-1,T)+1;
end

