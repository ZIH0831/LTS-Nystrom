function digest = shared_hash_array(X, y)
%SHARED_HASH_ARRAY SHA-256 fingerprint of one generated prediction sample.
% The dimensions are included so differently shaped arrays cannot collide by
% merely having the same flattened bytes.

    validateattributes(X, {'double'}, {'2d','real','finite'});
    validateattributes(y, {'double'}, {'column','real','finite'});
    payload = [double(size(X,1)); double(size(X,2)); double(numel(y)); X(:); y(:)];
    md = java.security.MessageDigest.getInstance('SHA-256');
    md.update(typecast(payload, 'int8'));
    digest = string(lower(reshape(dec2hex(typecast(md.digest(), 'uint8'), 2).', 1, [])));
end
