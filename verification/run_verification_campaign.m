function [results, db, rvm, coverage, summary, runFolder] = run_verification_campaign(testIDs)
    % With no argument run the entire specification; explicit IDs run a subset.
    fullCampaign = nargin == 0;
    project = currentProject;
    root = project.RootFolder;
    config = engineering_project_config(root);
    assert_saved_configuration();

    % Each invocation owns a new evidence directory. No previous run is edited.
    folder = fullfile(config.artifacts, "verification");
    runs = fullfile(folder, "runs");
    if ~isfolder(runs), mkdir(runs); end
    started_utc = datetime("now", TimeZone="UTC");
    stamp = started_utc;
    stamp.Format = "yyyyMMdd'T'HHmmssSSS'Z'";
    [~, suffix] = fileparts(tempname(runs));
    runFolder = fullfile(runs, string(stamp) + "_" + string(suffix));
    assert(~isfolder(runFolder), "Evidence directory already exists.");
    [ok, message] = mkdir(runFolder);
    assert(ok, "%s", message);
    mkdir(fullfile(runFolder, "tests"));
    fprintf("Evidence directory: %s\n", runFolder);

    % Without a final manifest the directory is an incomplete run.
    capture_verification_provenance(root, runFolder, "start", config);
    matlab_version = version;
    installed_products = ver;
    platform = computer;
    save(fullfile(runFolder, "environment.mat"), "started_utc", ...
        "matlab_version", "installed_products", "platform", "config");

    % Fresh export, never reuse an index.json from a previous campaign.
    exportFolder = fullfile(runFolder, "strictdoc_export");
    export_requirements(exportFolder, config);
    files = dir(fullfile(exportFolder, "**", "index.json"));
    assert(numel(files) == 1, "Expected exactly one StrictDoc JSON export.");
    source = fullfile(files(1).folder, files(1).name);
    filename = fullfile(runFolder, "requirements.json");
    [ok, message] = copyfile(source, filename);
    assert(ok, "%s", message);
    db = import_requirements(filename);

    if fullCampaign
        testIDs = db.tests.test_id;
    else
        testIDs = string(testIDs(:));
        assert(~isempty(testIDs) && all(~ismissing(testIDs)) && ...
            all(ismember(testIDs, db.tests.test_id)), "Invalid test selection.");
        assert(numel(unique(testIDs)) == numel(testIDs), "Duplicate test selection.");
    end
    selected = db.tests(ismember(db.tests.test_id, testIDs), :);
    % Archive the static dependency index under the same evidence manifest.
    % Failure does not prevent verification, but blocks selective planning.
    try
        [dependencyIndex, ~, ~, dependencySeeds] = assess_test_dependencies(db);
        save(fullfile(runFolder, "dependencies.mat"), ...
            "dependencyIndex", "dependencySeeds");
    catch ME
        warning("OmegaGNC:DependencySnapshot", ...
            "Dependency snapshot unavailable: %s", ME.message);
        dependencyFile = fullfile(runFolder, "dependencies.mat");
        if isfile(dependencyFile), delete(dependencyFile); end
    end
    assert_saved_configuration();
    reports = cell(height(selected), 1);
    evidenceFiles = strings(height(selected), 1);
    for i = 1:height(selected)
        % Use generated filenames, not unvalidated requirement identifiers.
        evidenceFiles(i) = "tests/" + compose("test_%04d.mat", i);
        evidenceFile = fullfile(runFolder, evidenceFiles(i));
        reports{i} = run_test_case(db, selected.test_id(i), evidenceFile);
    end

    if isempty(reports)
        results = db.criteria([], :);
        results.value = zeros(0,1);
        results.passed = false(0,1);
        results.numerical_tolerance = zeros(0,1);
        results.status = strings(0,1);
        results.error_message = strings(0,1);
        results.test_id = strings(0,1);
    else
        results = vertcat(reports{:});
    end

    testEvidence = table(selected.test_id, evidenceFiles, ...
        'VariableNames', {'test_id', 'evidence_file'});
    rvm = build_rvm(db, results);
    [coverage, summary] = assess_coverage(db, rvm);
    disp(summary);

    finished_utc = datetime("now", TimeZone="UTC");
    save(fullfile(runFolder, "campaign.mat"), "results", "db", "rvm", ...
        "coverage", "summary", "testEvidence", "started_utc", "finished_utc", ...
        "fullCampaign", "testIDs", "-v7.3");
    writetable(testEvidence, fullfile(runFolder, "test_evidence.csv"));
    reportFile = export_verification_report(db, results, rvm, coverage, summary, ...
        fullfile(runFolder, "Verification_Report.xlsx"));

    % Do not finalize evidence if unsaved changes occurred during execution.
    assert_saved_configuration();
    capture_verification_provenance(root, runFolder, "finish", config);
    provenance = jsondecode(fileread(fullfile(runFolder, "manifest.json")));
    if string(provenance.source_state) ~= "UNCHANGED_CLEAN"
        warning("OmegaGNC:EvidenceSourceState", ...
            "Evidence source state: %s. Not a clean Git baseline.", provenance.source_state);
    end

    % Keep the familiar latest report; failure here cannot erase evidence.
    latest = fullfile(folder, "Verification_Report.xlsx");
    if fullCampaign
        [ok, message] = copyfile(reportFile, latest, 'f');
        if ~ok
            warning("OmegaGNC:LatestReport", "Could not refresh latest report: %s", message);
        end
    end
    fprintf("\nVerification campaign completed.\n");
    fprintf("Test cases executed: %d/%d\n", height(selected), height(db.tests));
    fprintf("PASS: %d, FAIL: %d, ERROR: %d\n", ...
        nnz(results.passed), nnz(results.status == "FAIL"), nnz(results.status == "ERROR"));
    fprintf("Evidence: %s\n", runFolder);
end
