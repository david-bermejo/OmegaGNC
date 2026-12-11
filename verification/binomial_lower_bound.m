function lower = binomial_lower_bound(k,n,confidence)
%BINOMIAL_LOWER_BOUND One-sided exact Clopper-Pearson lower confidence bound.
% Valid for a fixed number of independent Bernoulli trials with common p.
    validateattributes(n,{'numeric'},{'real','scalar','finite','integer','positive'});
    validateattributes(k,{'numeric'},{'real','scalar','finite','integer','nonnegative','<=',n});
    validateattributes(confidence,{'numeric'},{'real','scalar','finite','>',0,'<',1});
    k = double(k); n = double(n); confidence = double(confidence);
    if k==0
        lower = 0;
    elseif k==n
        lower = exp(log1p(-confidence)/n);
    else
        lower = betaincinv(1-confidence,k,n-k+1);
    end
end
