function requested = campaign_dependency_snapshot_requested(options)
%CAMPAIGN_DEPENDENCY_SNAPSHOT_REQUESTED Resolve the explicit opt-in policy.
% The normal execution path never refreshes technical dependencies.
    if nargin == 0, options = struct(); end
    options = normalize_campaign_execution(options);
    requested = false;
    explicit = isfield(options,'DependencySnapshot');
    if explicit, requested = options.DependencySnapshot; end
    setting = string(getenv('ENGINEERING_STUDIO_DEPENDENCY_SNAPSHOT'));
    if isempty(getenv('ENGINEERING_STUDIO_CONTROL')) || strlength(setting)==0
        return
    end
    assert(ismember(setting,["on","off"]), ...
        'Engineering:Campaign:InvalidOptions','Invalid dependency snapshot setting.');
    fromStudio = setting=="on";
    assert(~explicit || requested==fromStudio, ...
        'Engineering:Campaign:InvalidOptions','Conflicting dependency snapshot settings.');
    requested = fromStudio;
end
