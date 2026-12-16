function capture_verification_provenance(root, runFolder, action, config)
%CAPTURE_VERIFICATION_PROVENANCE Record source identity using project Python.
    if nargin < 4, config = engineering_project_config(root); end
    expected = replace(string(fullfile(root,"engineering","tools")),"\","/");
    actual = replace(string(config.tools),"\","/");
    if ispc, same = strcmpi(actual,expected); else, same = strcmp(actual,expected); end
    assert(same,'Engineering:FrameworkLocation','Official evidence requires the framework inside the project at engineering/.');
    executable = config.python;
    script = fullfile(config.tools, "verification_provenance.py");
    assert(isfile(executable) && isfile(script), ...
        "Verification provenance tool or project Python not found.");
    assert(ismember(string(action), ["start", "finish"]), ...
        "Invalid provenance action.");
    command = sprintf('"%s" "%s" %s "%s" "%s"', ...
        executable, script, action, root, runFolder);
    [status, output] = system(command);
    fprintf("%s", output);
    assert(status == 0, "Could not capture verification provenance.");
end
