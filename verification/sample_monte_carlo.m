function [configs, draws, parameters] = sample_monte_carlo(cfg, count, seed)
%SAMPLE_MONTE_CARLO Generate independent or correlated normal parameter draws, without eval.
% The explicit local random stream leaves MATLAB's global stream unchanged.
    assert(isnumeric(count) && isscalar(count) && isreal(count) && ...
        isfinite(count) && count >= 2 && count == fix(count), "Invalid sample count.");
    assert(isnumeric(seed) && isscalar(seed) && isreal(seed) && ...
        isfinite(seed) && seed >= 0 && seed <= 2^32-1 && seed == fix(seed), "Invalid seed.");
    assert(isstruct(cfg) && isscalar(cfg) && isfield(cfg,'monte_carlo'), ...
        "Monte Carlo scenario must define dispersions.");
    d = cfg.monte_carlo;
    assert(isstruct(d) && ~isempty(d) && all(isfield(d,{'path','distribution','a','b'})), ...
        "Invalid dispersion definitions.");
    cfg = rmfield(cfg,'monte_carlo');
    correlated = isfield(cfg,'monte_carlo_correlation');
    if correlated
        correlation = cfg.monte_carlo_correlation;
        cfg = rmfield(cfg,'monte_carlo_correlation');
        assert(isa(correlation,'double') && isreal(correlation) && ...
            isequal(size(correlation),[numel(d),numel(d)]) && ...
            all(isfinite(correlation),'all'), 'Engineering:MonteCarlo:InvalidCorrelation', "Invalid correlation matrix.");
        assert(all(diag(correlation)==1) && ...
            all(abs(correlation)<=1,'all') && issymmetric(correlation), ...
            'Engineering:MonteCarlo:InvalidCorrelation', "Correlation matrix must be symmetric with unit diagonal.");
        [R,flag] = chol(correlation);
        assert(flag==0,'Engineering:MonteCarlo:InvalidCorrelation', "Correlation matrix must be positive definite.");
    end
    mu = zeros(1,numel(d));
    sigma = zeros(1,numel(d));
    stream = RandStream('mt19937ar','Seed',seed,'NormalTransform','Inversion');
    parameters = strings(1,numel(d));
    draws = zeros(count,numel(d));
    subs = cell(1,numel(d));
    for j = 1:numel(d)
        path = string(d(j).path);
        assert(isscalar(path) && ~ismissing(path), "Invalid parameter path.");
        parts = split(path,'.');
        assert(all(cellfun(@isvarname,cellstr(parts))), "Invalid parameter path: %s",path);
        ref = repmat(struct('type','.','subs',''),1,numel(parts));
        for k = 1:numel(parts), ref(k).subs = char(parts(k)); end
        value = subsref(cfg,ref); % Reject missing paths before running any simulation.
        assert(isa(value,'double') && isscalar(value) && isreal(value) && isfinite(value), ...
            "Dispersion target must be an existing finite scalar double: %s",path);
        parameters(j) = path;
        subs{j} = ref;
        a = d(j).a; b = d(j).b;
        assert(isa(a,'double') && isa(b,'double') && isscalar(a) && isscalar(b) && ...
            isreal(a) && isreal(b) && isfinite(a) && isfinite(b), "Invalid dispersion parameters.");
        switch string(d(j).distribution)
            case "Uniform"
                assert(~correlated, 'Engineering:MonteCarlo:IncompatibleDistribution', "Correlated sampling currently requires all Normal distributions.");
                assert(b > a && isfinite(b-a), "Invalid uniform bounds: %s",path);
                draws(:,j) = a + (b-a)*rand(stream,count,1);
            case "Normal"
                assert(b > 0, "Normal standard deviation must be positive: %s",path);
                if correlated
                    mu(j) = a; sigma(j) = b;
                else
                    draws(:,j) = a + b*randn(stream,count,1);
                end
            otherwise
                error("Unsupported distribution: %s",string(d(j).distribution));
        end
    end
    assert(numel(unique(parameters)) == numel(parameters), 'Engineering:MonteCarlo:DuplicateDispersion', "Duplicate dispersed parameter.");
    if correlated
        % Cov(X) = diag(sigma)*correlation*diag(sigma).
        draws = mu + (randn(stream,count,numel(d))*R).*sigma;
    end
    assert(all(isfinite(draws),'all'), "Nonfinite parameter draw.");
    configs = cell(count,1);
    for i = 1:count
        sample = cfg;
        for j = 1:numel(d)
            sample = subsasgn(sample,subs{j},draws(i,j));
        end
        configs{i} = sample;
    end
end
