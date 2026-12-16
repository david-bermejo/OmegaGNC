function [report, auditFolder] = audit_verification_evidence(runFolder)
%AUDIT_VERIFICATION_EVIDENCE Check archived evidence without re-running simulation.
    project = currentProject;
    root = project.RootFolder;
    config = engineering_project_config(root);
    assert_saved_configuration();
    runs = fullfile(config.artifacts, "verification", "runs");
    if nargin < 1
        entries = dir(runs);
        entries = entries([entries.isdir]);
        names = string({entries.name});
        names = sort(names(~ismember(names, [".", ".."])), 'descend');
        assert(~isempty(names), "No verification runs found.");
        runFolder = fullfile(runs, names(1));
    end
    assert(isfolder(runFolder), "Evidence folder does not exist.");
    % Resolve relative paths before the export temporarily changes directory.
    [ok, info] = fileattrib(runFolder);
    assert(ok, "Cannot resolve evidence directory.");
    runFolder = string(info.Name);
    audits = fullfile(config.artifacts, "verification", "audits");
    if ~isfolder(audits), mkdir(audits); end
    auditFolder = string(tempname(audits));
    [ok, message] = mkdir(auditFolder);
    assert(ok, "%s", message);

    executable = config.python;
    script = fullfile(config.tools, "verification_audit.py");
    assert(isfile(executable) && isfile(script), "Audit tool not found.");
    capture_verification_provenance(root, auditFolder, "start", config);
    exportFolder = fullfile(auditFolder, "strictdoc_export");
    exportArgs = "";
    try
        export_requirements(exportFolder, config);
        files = dir(fullfile(exportFolder, "**", "index.json"));
        assert(numel(files) == 1, "Expected one StrictDoc JSON export.");
        filename = fullfile(files(1).folder, files(1).name);
        exportArgs = sprintf(' --current-export "%s" --before-export "%s"', ...
            filename, fullfile(auditFolder, "source_before.json"));
    catch ME
        warning("Engineering:AuditExport", "Current requirements export failed: %s", ME.message);
    end
    outputFile = fullfile(auditFolder, "source_audit.json");
    command = sprintf('"%s" "%s" "%s" "%s" "%s"%s', ...
        executable, script, root, runFolder, outputFile, exportArgs);
    [status, output] = system(command);
    fprintf("%s", output);
    assert(status == 0, "Evidence audit failed.");
    report = jsondecode(fileread(outputFile));
    report.source_status = report.status;
    report.matlab_environment = "NOT_CHECKED";
    % Only load the recorded environment once its artifact hash was checked.
    if string(report.integrity) == "PASS"
        try
            old = load(fullfile(runFolder, "environment.mat"), ...
                "matlab_version", "installed_products", "platform");
            currentProducts = ver;
            oldProducts = sort(string({old.installed_products.Name}) + "|" + ...
                string({old.installed_products.Version}) + "|" + string({old.installed_products.Release}));
            newProducts = sort(string({currentProducts.Name}) + "|" + ...
                string({currentProducts.Version}) + "|" + string({currentProducts.Release}));
            if string(old.matlab_version) == string(version) && ...
                    string(old.platform) == string(computer) && isequal(oldProducts, newProducts)
                report.matlab_environment = "MATCH";
            else
                report.matlab_environment = "CHANGED";
                if string(report.status) == "CURRENT", report.status = "STALE"; end
            end
        catch ME
            report.matlab_environment = "UNKNOWN";
            report.environment_error = string(ME.message);
            if string(report.status) == "CURRENT", report.status = "UNDETERMINED"; end
        end
    end
    % Keep all audit artifacts outside the original evidence package.
    report.run_folder = runFolder;
    report.audited_utc = string(datetime("now", TimeZone="UTC"));
    fid = fopen(fullfile(auditFolder, "audit.json"), 'w', 'n', 'UTF-8');
    assert(fid >= 0, "Cannot write audit report.");
    cleanup = onCleanup(@() fclose(fid));
    fprintf(fid, '%s\n', jsonencode(report, PrettyPrint=true));
    fprintf("Evidence status: %s (MATLAB environment: %s)\n", ...
        report.status, report.matlab_environment);
    fprintf("Changed source files: %d\n", numel(report.changed_files));
    fprintf("Audit: %s\n", auditFolder);
end
