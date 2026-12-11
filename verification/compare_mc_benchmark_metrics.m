function [match, detail] = compare_mc_benchmark_metrics(a,b,absTol,relTol)
%COMPARE_MC_BENCHMARK_METRICS Compare every sample, not just aggregates.
% Tolerances are for benchmark equivalence, NOT requirement acceptance.
    if nargin < 3, absTol = 1e-9; end
    if nargin < 4, relTol = 1e-8; end
    match = false;
    detail = "";
    if ~isequal(a.sample_ids,b.sample_ids) || any(a.status~="OK") || any(b.status~="OK")
        detail = "Missing or failed samples"; return
    end
    for i=1:numel(a.sample_ids)
        x=a.metrics{i}; y=b.metrics{i};
        names=sort(fieldnames(x));
        if ~isequal(names,sort(fieldnames(y))) || ~isequaln(a.units{i},b.units{i})
            detail="Metric or unit schema differs at sample "+i; return
        end
        for j=1:numel(names)
            name=names{j}; u=x.(name); v=y.(name);
            if ~(isscalar(u)&&isscalar(v)&&isreal(u)&&isreal(v)&& ...
                    (isnumeric(u)||islogical(u))&&(isnumeric(v)||islogical(v)))
                detail="Invalid metric: "+string(name); return
            end
            if islogical(u)||islogical(v)
                equal=isequal(u,v);
            else
                u=double(u); v=double(v);
                equal=isfinite(u)&&isfinite(v)&&abs(u-v)<=absTol+relTol*max(abs(u),abs(v));
            end
            if ~equal
                detail="Sample "+i+": "+string(name)+" differs or is nonfinite"; return
            end
        end
    end
    match=true;
    detail="All sample metrics match within benchmark tolerances";
end
