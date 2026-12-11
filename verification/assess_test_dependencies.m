function [index, G, db, seeds] = assess_test_dependencies(db)
%ASSESS_TEST_DEPENDENCIES Discover static dependencies per declared test.
% The index is advisory; it does not authorize selective evidence reuse.
    project = currentProject;
    root = string(project.RootFolder);
    assert_saved_configuration();

    if nargin == 0
        folder = fullfile(root, "generated", "dependencies");
        if ~isfolder(folder), mkdir(folder); end
        exportFolder = tempname(folder);
        export_requirements(exportFolder);
        files = dir(fullfile(exportFolder, "**", "index.json"));
        assert(numel(files) == 1, "Expected exactly one StrictDoc JSON export.");
        db = import_requirements(fullfile(files(1).folder, files(1).name));
    end

    % Explicit seeds are necessary: the runner invokes scenario and evaluator
    % functions dynamically, so a static scan of the runner is not sufficient.
    seeds = table('Size', [0 4], ...
        'VariableTypes', repmat({'string'},1,4), ...
        'VariableNames', {'test_id','role','entry_point','file'});
    for i = 1:height(db.tests)
        t = db.tests(i,:);
        names = [t.model; t.scenario; t.evaluator];
        roles = ["Model"; "Scenario"; "Evaluator"];
        paths = [model_file(t.model); string(which(char(t.scenario))); ...
            string(which(char(t.evaluator)))];
        for j = 1:numel(roles)
            seeds(end+1,:) = {t.test_id, roles(j), names(j), paths(j)};
        end
    end

    % Native dependency analysis, including expressions in block parameters.
    % Generated-code traceability is deliberately not enabled.
    updateDependencies(project, ReanalyzeAll=true, AnalyzeModelParameters=true);
    G = project.Dependencies;
    index = build_test_dependency_index(G, seeds, root);
    assert_saved_configuration();

    fprintf('\nTest dependency analysis (static, advisory).\n');
    disp(index(:, ["test_id","role","artifact","scope","status"]));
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
