function rows = scenario_dispersion_summary(cfg)
%SCENARIO_DISPERSION_SUMMARY Display existing declarations; never sample/validate.
% Preserve order (the same order used by monte_carlo_correlation).
    rows=[];
    if ~isstruct(cfg)||~isscalar(cfg)||~isfield(cfg,'monte_carlo'), return; end
    d=cfg.monte_carlo;
    if ~isstruct(d)||~all(isfield(d,{'path','distribution','a','b'}))||isempty(d), return; end
    assert(numel(d)<=5000,'Engineering:ScenarioContext:Limit','Too many dispersions for the scenario preview.');
    result=repmat(struct('index',"",'path',"",'distribution',"",'a',"",'b',""),numel(d),1);
    for k=1:numel(d)
        result(k)=struct('index',string(k),'path',label(d(k).path),'distribution',label(d(k).distribution), ...
            'a',parameter(d(k).a),'b',parameter(d(k).b));
    end
    rows=result;
end
function out=label(value)
    if (isstring(value)&&isscalar(value)&&~ismissing(value))||(ischar(value)&&isrow(value))
        out=string(value);
        if strlength(out)>1024, out=extractBefore(out,1025)+" ..."; end
    else, out="(see raw declarations)";
    end
end
function out=parameter(value)
    if isa(value,'double')&&isscalar(value)&&isreal(value)
        out=string(mat2str(full(value),12));
    else, out="(see raw declarations)";
    end
end
