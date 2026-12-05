function capture_verification_provenance(root, runFolder, action)
%CAPTURE_VERIFICATION_PROVENANCE Record source identity using project Python.
    executable = fullfile(root, ".venv", "Scripts", "python.exe");
    script = fullfile(root, "tools", "verification_provenance.py");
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
