function options = studio_campaign_profile(mode,workers)
%STUDIO_CAMPAIGN_PROFILE Explicit opt-in simulation options (contract v1).
% No override for 'project'. Explicit profiles are not qualified baselines.
    if nargin<1, mode="project"; end
    if nargin<2, workers=1; end
    mode=string(mode);
    if isscalar(mode) && ~ismissing(mode) && strlength(mode)==0, mode="project"; end
    assert(isscalar(mode) && ~ismissing(mode) && ...
        ismember(mode,["project","normal","accelerator","rapid-accelerator"]), ...
        'Engineering:Campaign:InvalidSimulationProfile','Unknown simulation profile.');
    options=struct();
    if mode=="project", return; end
    assert(isnumeric(workers)&&isscalar(workers)&&workers==1, ...
        'Engineering:Campaign:UnsupportedSimulationProfile','Explicit profiles require one worker.');
    options=struct('SimulationMode',mode,'FastRestart',"off");
    if mode=="rapid-accelerator"
        options.RapidAcceleratorUpToDateCheck="on";
    end
end
