
function export_requirements(destination, config)

    if nargin < 2, config = engineering_project_config(); end
    executable = config.strictdoc;
    source = config.requirements;

    if nargin < 1
        destination = fullfile(config.artifacts, "requirements");
    end

    assert(isfile(executable), ...
        "StrictDoc executable not found.");

    previousFolder = pwd;
    cleanup = onCleanup(@() cd(previousFolder));

    assert(isfolder(source), "Engineering:RequirementsMissing", "Requirements directory not found: %s", source);
    cd(source);

    command = sprintf( ...
        '"%s" export . --formats=json --output-dir "%s"', ...
        executable, destination);

    [status, output] = system(command);

    disp(output);

    assert(status == 0, ...
        "StrictDoc export failed.");

end
