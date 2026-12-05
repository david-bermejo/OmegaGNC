
function export_requirements(destination)

    project = currentProject;
    root = project.RootFolder;

    executable = fullfile(root, ...
        ".venv", "Scripts", "strictdoc.exe");

    source = fullfile(root, "requirements");

    if nargin < 1
        destination = fullfile(root, "generated", "requirements");
    end

    assert(isfile(executable), ...
        "StrictDoc executable not found.");

    previousFolder = pwd;
    cleanup = onCleanup(@() cd(previousFolder));

    cd(source);

    command = sprintf( ...
        '"%s" export . --formats=json --output-dir "%s"', ...
        executable, destination);

    [status, output] = system(command);

    disp(output);

    assert(status == 0, ...
        "StrictDoc export failed.");

end
