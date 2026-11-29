function inxs = leverage_scores_global(X, num)
    % Compute leverage scores from the candidate inputs.
    % lambda: regularization parameter
    % num: number of indices with the largest leverage scores to return
    n = size(X,1);
    X = zscore(X);
    lambda = 1/sqrt(n);
    gamma = 2;
    D=pdist2(X, X, 'euclidean');
    K = exp(-D.^2/ (2 * gamma));
    
    % Construct the regularized kernel matrix.

    % Compute the inverse of K + n*lambda*I.
    I = eye(n); % Identity matrix.
    % Solve the linear system for the inverse.
    K_lambda_inv = (K + n*lambda*I) \ I; 
    
    % Compute the leverage scores.
    leverage_scores = diag( K*K_lambda_inv ); % The diagonal entries are the leverage scores.
    
    % Rank the candidate indices by leverage score.
    [~, order] = sort(leverage_scores, 'descend'); % Sort leverage scores in descending order.
    inxs = order(1:num); % Return the first num ranked indices.
end