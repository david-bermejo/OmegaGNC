function [filename, dataFile] = export_results_explorer(runFolder, maxTraces, maxPoints)
%EXPORT_RESULTS_EXPLORER Extract a bounded view of archived simulation data.
% No simulation, recompilation, or modifications to the evidence package.
    arguments
        runFolder (1,1) string
        maxTraces (1,1) double {mustBeInteger,mustBePositive} = 12
        maxPoints (1,1) double {mustBeInteger,mustBeGreaterThanOrEqual(maxPoints,2)} = 1500
    end
    project = currentProject;
    root = project.RootFolder;
    python = fullfile(root, '.venv', 'Scripts', 'python.exe');
    script = fullfile(root, 'tools', 'results_explorer.py');
    assert(isfile(python) && isfile(script), 'Results explorer tool not found.');
    [status, output] = system(sprintf('"%s" "%s" preflight "%s"',python,script,runFolder));
    assert(status==0, 'Evidence validation failed: %s',output);
    plan = jsondecode(output);
    data = struct('schema_version',1,'run_id',plan.run_id, ...
        'manifest_sha256',plan.manifest_sha256,'tests',{{}});
    for i = 1:numel(plan.tests)
        entry = plan.tests(i);
        evidence = load(entry.path,'test','metrics','units','simOut','monte_carlo','error_details');
        assert(string(evidence.test.test_id)==string(entry.test_id), 'Test evidence identity mismatch.');
        data.tests{end+1} = extract_results_view(evidence,maxTraces,maxPoints);
    end
    temp = string(tempname)+".json";
    cleanup = onCleanup(@() remove_temp(temp)); %#ok<NASGU>
    fid = fopen(temp,'w','n','UTF-8');
    assert(fid>=0,'Cannot write results snapshot.');
    closeFile = onCleanup(@() fclose(fid));
    fprintf(fid,'%s',jsonencode(data));
    clear closeFile
    [status, output] = system(sprintf('"%s" "%s" render "%s" "%s"',python,script,runFolder,temp));
    assert(status==0,'Results report generation failed: %s',output);
    filename = string(strtrim(output));
    assert(isfile(filename),'Results report not found.');
    dataFile = fullfile(fileparts(filename),'results.json');
end

function remove_temp(path)
    if isfile(path), delete(path); end
end
