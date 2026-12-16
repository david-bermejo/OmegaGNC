function [report,cfg] = inspect_test_scenario(test)
%INSPECT_TEST_SCENARIO Read-only projection of a declared test's scenario.
% This is the configuration before the simulation adapter and MC sampling,
% not an inventory of resolved Simulink block parameters or run evidence.
% Only trusted project functions may be executed. No model is loaded here.
    assert(istable(test) && height(test)==1, ...
        'Engineering:ScenarioInspection:InvalidTest','Expected exactly one test definition.');
    name = string(test.scenario);
    source = string(which(char(name)));
    assert(isscalar(source) && strlength(source)>0, ...
        'Engineering:ScenarioInspection:MissingScenario','Scenario function not found: %s',name);
    saved_rng = rng;
    restore_rng = onCleanup(@() rng(saved_rng)); %#ok<NASGU>
    % Match the runner's scenario initialization for Monte Carlo tests.
    if test.sample_count > 1
        rng(test.seed,"twister");
    end
    cfg = feval(char(name));
    report = struct('schema_version',1,'test_id',string(test.test_id), ...
        'title',string(test.title),'model',string(test.model),'scenario',name, ...
        'scenario_source',source,'adapter',resolve_simulation_adapter(test), ...
        'sample_count',double(test.sample_count),'seed',"Not declared", ...
        'parameters',[],'uncertainties',[]);
    if test.sample_count > 1, report.seed=string(test.seed); end
    % Keep the original values and metadata in MATLAB; this is only a bounded
    % display projection. Never serialize complete arrays or object contents.
    rows = repmat(struct('path',"",'type',"",'dimensions',"",'preview',""),5000,1);
    groups = false(5000,1);
    n = 0;
    if isstruct(cfg) && isscalar(cfg) && ~isempty(fieldnames(cfg))
        rootFields = fieldnames(cfg);
        for k = 1:numel(rootFields)
            rootField = rootFields{k};
            visit(cfg.(rootField),string(rootField),1,ismember(string(rootField),["monte_carlo","monte_carlo_correlation"]));
        end
    else
        visit(cfg,"<scenario>",1,false);
    end
    rows=rows(1:n); groups=groups(1:n);
    report.dispersions = scenario_dispersion_summary(cfg);
    if any(~groups), report.parameters = rows(~groups); end
    if any(groups), report.uncertainties = rows(groups); end
    % MATLAB encodes a scalar struct as an object, and an empty struct as [].

    function visit(value,path,depth,isMC)
        % A bounded tree projection, not a second parameter database.
        if isstruct(value) && ~isempty(value) && depth<16 && numel(value)<=1000 && ~isempty(fieldnames(value))
            fields=fieldnames(value);
            for i=1:numel(value)
                base=path;
                if ~isscalar(value), base=path+"("+string(i)+")"; end
                for f=1:numel(fields)
                    field=fields{f};
                    visit(value(i).(field),base+"."+string(field),depth+1,isMC);
                end
            end
            return
        end
        assert(n<numel(rows),'Engineering:ScenarioInspection:Limit','Scenario preview exceeds 5000 rows; use MATLAB native tools.');
        n=n+1;
        rows(n).path=path;
        rows(n).type=string(class(value));
        rows(n).dimensions=join(string(size(value))," x ");
        rows(n).preview=preview(value);
        groups(n)=isMC;
    end
end

function text = preview(value)
    if isempty(value)
        text="(empty)";
    elseif (isnumeric(value)||islogical(value)) && isscalar(value) && ~isobject(value)
        if isfloat(value), text=string(mat2str(full(value),12));
        elseif islogical(value), text=string(value);
        else, text=string(value); end
    elseif (isnumeric(value)||islogical(value)) && ismatrix(value) && numel(value)<=64 && ~isobject(value) && ~issparse(value)
        if isfloat(value)||islogical(value), text=string(mat2str(value,12));
        else, text="(array; inspect in MATLAB)"; end
    elseif ischar(value) && isrow(value)
        text=string(value(1:min(end,1024)));
        if numel(value)>1024, text=text+" …"; end
    elseif isstring(value) && isscalar(value)
        if ismissing(value), text="(missing)";
        else
            text=extractBefore(value,min(strlength(value)+1,1025));
            if strlength(value)>1024, text=text+" …"; end
        end
    else
        text="(inspect in MATLAB)";
    end
end
