function [index, G, db, seeds, analysis] = assess_test_dependencies(db, mode, config)
%ASSESS_TEST_DEPENDENCIES Discover static dependencies per declared test.
% Existing graph is read-only and its freshness is UNKNOWN.
% Explicit full/incremental refresh is separate from ordinary campaigns.
% The index is advisory; it does not authorize selective evidence reuse.
    if nargin < 2, mode = "existing"; end
    mode = string(mode);
    assert(isscalar(mode) && ismember(mode,["existing","incremental","full"]), ...
        'Engineering:Dependencies:InvalidMode','Expected existing, incremental or full.');
    project = currentProject;
    root = string(project.RootFolder);
    assert_saved_configuration();

    if nargin < 3, config = engineering_project_config(root); end
    if nargin == 0 || isempty(db)
        folder = fullfile(config.artifacts, "dependencies");
        if ~isfolder(folder), mkdir(folder); end
        exportFolder = tempname(folder);
        export_requirements(exportFolder, config);
        files = dir(fullfile(exportFolder, "**", "index.json"));
        assert(numel(files) == 1, "Expected exactly one StrictDoc JSON export.");
        db = import_requirements(fullfile(files(1).folder, files(1).name));
    end

    % Resolve each distinct model/function name once. Adapter validation still
    % runs per test, so an invalid definition cannot be hidden by caching.
    timer = tic;
    n = height(db.tests);
    adapters = strings(n,1);
    for i = 1:n
        adapters(i) = resolve_simulation_adapter(db.tests(i,:));
    end
    entryPoints = [string(db.tests.model),string(db.tests.scenario), ...
        string(db.tests.evaluator),adapters];
    resolved = strings(n,4);
    if n > 0
        [models,~,modelGroup] = unique(entryPoints(:,1),'stable');
        modelPaths = strings(numel(models),1);
        for i = 1:numel(models), modelPaths(i) = model_file(models(i)); end
        resolved(:,1) = modelPaths(modelGroup);
        functions = entryPoints(:,2:4);
        [functionNames,~,functionGroup] = unique(functions(:),'stable');
        functionPaths = strings(numel(functionNames),1);
        for i = 1:numel(functionNames)
            functionPaths(i) = string(which(char(functionNames(i))));
        end
        resolved(:,2:4) = reshape(functionPaths(functionGroup),n,3);
    end
    test_id = repelem(string(db.tests.test_id),4,1);
    role = repmat(["Model";"Scenario";"Evaluator";"Adapter"],n,1);
    entry_point = reshape(entryPoints.',[],1);
    file = reshape(resolved.',[],1);
    seeds = table(test_id,role,entry_point,file);
    seed_seconds = toc(timer);

    % MATLAB owns invalidation of its native dependency cache. A full scan
    % remains available for baseline qualification or troubleshooting.
    timer = tic;
    if mode == "full"
        updateDependencies(project, ReanalyzeAll=true, AnalyzeModelParameters=true);
    elseif mode == "incremental"
        updateDependencies(project, AnalyzeModelParameters=true);
    end
    native_seconds = toc(timer);
    if mode == "existing", native_seconds = 0; end
    timer = tic;
    G = project.Dependencies;
    graph_read_seconds = toc(timer);
    timer = tic;
    [index, stats] = build_test_dependency_index(G, seeds, root, config.artifacts);
    index_seconds = toc(timer);
    assert_saved_configuration();
    analysis = struct('schema_version',2,'requested_mode',mode, ...
        'freshness',"UNKNOWN",'analyze_model_parameters',mode~="existing", ...
        'seed_seconds',seed_seconds,'native_seconds',native_seconds, ...
        'graph_read_seconds',graph_read_seconds,'index_seconds',index_seconds, ...
        'matlab_version',version,'stats',stats);
    if mode ~= "existing", analysis.freshness = "REFRESHED"; end
    fprintf('Dependencies (%s): native %.3f s | graph %.3f s | seeds %.3f s | index %.3f s | %d nodes | %d edges | %d traversals for %d seeds | %d rows\n', ...
        mode,native_seconds,graph_read_seconds,seed_seconds,index_seconds,stats.graph_nodes, ...
        stats.graph_edges,stats.graph_traversals,stats.seed_count,stats.index_rows);

end

function file = model_file(name)
    [~,~,ext] = fileparts(name);
    if strlength(ext) == 0
        file = string(which(char(name + ".slx")));
        if file == ""
            file = string(which(char(name + ".mdl")));
        end
    else
        file = string(which(char(name)));
    end
end
