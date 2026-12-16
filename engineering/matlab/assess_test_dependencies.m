function [index, G, db, seeds, analysis] = assess_test_dependencies(db, mode)
%ASSESS_TEST_DEPENDENCIES Discover static dependencies per declared test.
% The index is advisory; it does not authorize selective evidence reuse.
    if nargin < 2, mode = "incremental"; end
    mode = string(mode);
    assert(isscalar(mode) && ismember(mode,["incremental","full"]), ...
        'Engineering:Dependencies:InvalidMode','Expected incremental or full.');
    project = currentProject;
    root = string(project.RootFolder);
    assert_saved_configuration();

    if nargin == 0 || isempty(db)
        config = engineering_project_config(root);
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
    else
        updateDependencies(project, AnalyzeModelParameters=true);
    end
    G = project.Dependencies;
    native_seconds = toc(timer);
    timer = tic;
    [index, stats] = build_test_dependency_index(G, seeds, root);
    index_seconds = toc(timer);
    assert_saved_configuration();
    analysis = struct('schema_version',1,'requested_mode',mode, ...
        'analyze_model_parameters',true,'seed_seconds',seed_seconds, ...
        'native_seconds',native_seconds,'index_seconds',index_seconds, ...
        'matlab_version',version,'stats',stats);
    fprintf('Dependencies (%s): native %.3f s | seeds %.3f s | index %.3f s | %d nodes | %d edges | %d traversals for %d seeds | %d rows\n', ...
        mode,native_seconds,seed_seconds,index_seconds,stats.graph_nodes, ...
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
