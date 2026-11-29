function B = ridgesvd(Y,X,lambda)

% Y       Tx1
% X       TxP
% lambda  Lx1
% B       PxL



if sum(isnan(X(:)))+sum(isnan(Y))>0
    error('missing data')
end

L       = length(lambda);
[U,D,V] = svd(X);
D       = diag(D);
[T,P]   = size(X);

if T>=P
    compl   = zeros(P,T-P);
else
    compl   = zeros(P-T,T);
end
B       = nan(P,L);

for l=1:L
    if T>=P
        B(:,l)      = V*[diag(D./(D.^2+lambda(l))),compl]*U'*Y;
    else
        B(:,l)      = V*[diag(D./(D.^2+lambda(l)));compl]*U'*Y;
    end   
    
end


