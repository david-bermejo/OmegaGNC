function view = extract_results_view(evidence,maxTraces,maxPoints)
%EXTRACT_RESULTS_VIEW Convert scalar logged signals and metrics to plain data.
% Preview points are thinned uniformly, not used for verification calculations.
    view = struct('test_id',string(evidence.test.test_id), ...
        'title',string(evidence.test.title),'sample_count',1, ...
        'status',{{'ERROR'}},'metrics',{{}},'parameters',{{}}, ...
        'traces',{{}},'warnings',{{}});
    isMC = isfield(evidence,'monte_carlo') && isstruct(evidence.monte_carlo) && ...
        isfield(evidence.monte_carlo,'sample_count');
    if isMC
        mc = evidence.monte_carlo;
        n = mc.sample_count;
        view.sample_count = n;
        view.status = cellstr(mc.status(:));
        sampleMetrics = mc.metrics;
        sampleUnits = mc.units;
        for j = 1:numel(mc.parameters)
            view.parameters{end+1} = column(string(mc.parameters(j)),"",mc.draws(:,j));
        end
        outputs = mc.simOut;
    else
        if isempty(evidence.error_details) || strlength(string(evidence.error_details))==0
            view.status = {'OK'};
        end
        % A Monte Carlo test that failed before sampling still has planned IDs.
        if isfield(evidence,'test') && istable(evidence.test) && ...
                ismember('sample_count',evidence.test.Properties.VariableNames) && evidence.test.sample_count>1
            view.sample_count = evidence.test.sample_count;
            view.status = repmat({'NOT_RUN'},view.sample_count,1);
            view.warnings{end+1} = 'Monte Carlo sample records unavailable; sample count is planned.';
            return
        end
        n = 1;
        sampleMetrics = {evidence.metrics};
        sampleUnits = {evidence.units};
        outputs = {evidence.simOut};
    end
    ok = find(string(view.status)=="OK");
    names = strings(0,1);
    for i = ok(:)'
        if isstruct(sampleMetrics{i})
            names = union(names,string(fieldnames(sampleMetrics{i})), 'stable');
        end
    end
    for name = names(:)'
        values = nan(n,1);
        unit = "";
        unitSet = false;
        compatible = true;
        for i = ok(:)'
            m = sampleMetrics{i}; u = sampleUnits{i};
            if ~isstruct(m) || ~isstruct(u) || ~isfield(m,name) || ~isfield(u,name)
                continue
            end
            x = m.(name); thisUnit = string(u.(name));
            if ~((isnumeric(x)||islogical(x)) && isreal(x) && isscalar(x)) || ...
                    ~isscalar(thisUnit) || ismissing(thisUnit)
                compatible = false; break
            end
            if ~unitSet, unit = thisUnit; unitSet = true; end
            if unit~=thisUnit, compatible = false; break; end
            values(i) = double(x);
        end
        if compatible
            view.metrics{end+1} = column(name,unit,values);
        else
            view.warnings{end+1} = "Skipped incompatible metric: "+name;
        end
    end
    if isempty(ok), return; end
    selected = ok(unique(round(linspace(1,numel(ok),min(maxTraces,numel(ok))))));
    for i = selected(:)'
        try
            logs = outputs{i}.logsout;
            assert(isa(logs,'Simulink.SimulationData.Dataset'),'Unsupported logging format.');
            [traces,warnings] = visit(logs,"",i,maxPoints);
            view.traces = [view.traces,traces];
            view.warnings = [view.warnings,warnings];
        catch ME
            view.warnings{end+1} = "Sample "+i+": "+string(ME.message);
        end
    end
    if numel(selected)<numel(ok)
        view.warnings{end+1} = "Time series preview contains "+numel(selected)+ ...
            " of "+numel(ok)+" successful samples; metrics use every archived sample.";
    end
end

function c = column(name,unit,values)
    c = struct('name',name,'unit',unit,'values',{num2cell(values(:)')});
end

function [traces,warnings] = visit(value,name,sampleID,maxPoints)
    traces = {}; warnings = {};
    if isa(value,'Simulink.SimulationData.Dataset')
        for k = 1:value.numElements
            element = value.getElement(k);
            child = string(element.Name);
            if strlength(child)==0, child="element_"+k; end
            [t,w] = visit(element.Values,join_name(name,child),sampleID,maxPoints);
            traces = [traces,t]; warnings = [warnings,w]; %#ok<AGROW>
        end
    elseif isstruct(value) && isscalar(value)
        for f = string(fieldnames(value))'
            [t,w] = visit(value.(f),join_name(name,f),sampleID,maxPoints);
            traces = [traces,t]; warnings = [warnings,w]; %#ok<AGROW>
        end
    elseif isa(value,'timeseries') && isscalar(value)
        x = double(value.Time(:)); y = value.Data;
        if isempty(x) || ~(isnumeric(y)||islogical(y)) || ~isreal(y) || numel(y)~=numel(x) || ...
                any(~isfinite(x)) || any(diff(x)<0)
            warnings{end+1} = "Unsupported or non-scalar signal: "+name; return
        end
        y = double(y(:));
        ix = unique(round(linspace(1,numel(x),min(maxPoints,numel(x)))));
        unit = string(value.DataInfo.Units); timeUnit = string(value.TimeInfo.Units);
        if isempty(unit), unit=""; end
        if isempty(timeUnit), timeUnit=""; end
        traces{end+1} = struct('name',name,'sample_id',sampleID, ...
            'unit',unit,'time_unit',timeUnit,'original_count',numel(x), ...
            'time',{num2cell(x(ix)')},'values',{num2cell(y(ix)')});
    else
        warnings{end+1} = "Unsupported logged value: "+name;
    end
end

function path = join_name(parent,child)
    if strlength(parent)==0, path=child; else, path=parent+"."+child; end
end
