function filename = export_verification_html(runFolder)
%EXPORT_VERIFICATION_HTML Render an archived campaign without running Simulink.
    project = currentProject;
    root = project.RootFolder;
    config = engineering_project_config(root);
    runs = fullfile(config.artifacts, "verification", "runs");
    if nargin < 1
        entries = dir(runs);
        entries = entries([entries.isdir]);
        names = string({entries.name});
        names = sort(names(~ismember(names, [".", ".."])), 'descend');
        complete = arrayfun(@(n) isfile(fullfile(runs, n, "manifest.json")), names);
        names = names(complete);
        assert(~isempty(names), "No completed verification runs found.");
        runFolder = fullfile(runs, names(1));
    end
    assert(isfolder(runFolder), "Evidence folder does not exist.");
    [ok, info] = fileattrib(runFolder);
    assert(ok, "Cannot resolve evidence directory.");
    runFolder = string(info.Name);
    [~, runID] = fileparts(runFolder);
    filename = fullfile(config.artifacts, "verification", "reports", runID, "index.html");
    python = config.python;
    script = fullfile(config.tools, "verification_html.py");
    assert(isfile(python) && isfile(script), "HTML report tool not found.");
    command = sprintf('"%s" "%s" "%s" --output "%s"', python, script, runFolder, filename);
    [status, output] = system(command);
    fprintf("%s", output);
    assert(status == 0 && isfile(filename), "HTML report generation failed.");
end
