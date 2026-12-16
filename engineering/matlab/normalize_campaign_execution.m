function options = normalize_campaign_execution(options)
%NORMALIZE_CAMPAIGN_EXECUTION Explicit opt-in; serial remains the default.
    if nargin==0, options=struct(); end
    assert(isstruct(options)&&isscalar(options)&& ...
        all(ismember(fieldnames(options),{'MonteCarloWorkers','SimulationProfile','DependencySnapshot'})), ...
        'Engineering:Campaign:InvalidOptions','Unsupported campaign execution options.');
    if ~isfield(options,'MonteCarloWorkers'), options.MonteCarloWorkers=1; end
    n=options.MonteCarloWorkers;
    assert(isnumeric(n)&&isreal(n)&&isscalar(n)&&isfinite(n)&&n>=1&&n==fix(n), ...
        'Engineering:Campaign:InvalidOptions','MonteCarloWorkers must be a positive integer.');
    options.MonteCarloWorkers=double(n);
    if isfield(options,'DependencySnapshot')
        assert(islogical(options.DependencySnapshot)&&isscalar(options.DependencySnapshot), ...
            'Engineering:Campaign:InvalidOptions','DependencySnapshot must be a scalar logical.');
    end
    if isfield(options,'SimulationProfile')
        studio_campaign_profile(options.SimulationProfile,n);
        options.SimulationProfile=string(options.SimulationProfile);
    end
end
