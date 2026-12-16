function [results, db, rvm, coverage, summary, runFolder] = run_verification_campaign(testIDs,executionOptions)
    % No arguments (or [], options) runs the full specification. Explicit IDs run a subset.
    fullCampaign = nargin == 0 || (nargin==2 && isempty(testIDs));
    if nargin<2, executionOptions=struct(); end
    studioMode=string(getenv('ENGINEERING_STUDIO_SIMULATION_PROFILE'));
    if strlength(studioMode)>0 && studioMode~="project"
        if isstruct(executionOptions) && isscalar(executionOptions) && isfield(executionOptions,'SimulationProfile')
            assert(isequal(string(executionOptions.SimulationProfile),studioMode), ...
                'Engineering:Campaign:InvalidSimulationProfile','Conflicting simulation profiles.');
        end
        assert(isstruct(executionOptions)&&isscalar(executionOptions), ...
            'Engineering:Campaign:InvalidOptions','Execution options must be a scalar struct.');
        executionOptions.SimulationProfile=studioMode;
    end
    execution_options=normalize_campaign_execution(executionOptions);
    simulation_profile=struct();
    if isfield(execution_options,'SimulationProfile')
        simulation_profile=studio_campaign_profile(execution_options.SimulationProfile,execution_options.MonteCarloWorkers);
    end
    studio_campaign_phase('configuration');
    dependencySetting = string(getenv('ENGINEERING_STUDIO_DEPENDENCY_SNAPSHOT'));
    if isempty(getenv('ENGINEERING_STUDIO_CONTROL')) || strlength(dependencySetting)==0
        dependencySetting="on";
    end
    assert(ismember(dependencySetting,["on","off"]), ...
        'Engineering:Campaign:InvalidOptions','Invalid dependency snapshot setting.');
    dependency_snapshot_requested = dependencySetting=="on";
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
    studio_campaign_phase('provenance');
    capture_verification_provenance(root, runFolder, "start", config);
    studio_archive_profile(runFolder,simulation_profile);
    if ~isempty(getenv('ENGINEERING_STUDIO_CONTROL')) && strcmp(getenv('ENGINEERING_STUDIO_CANCEL_V1'),'1')
        fprintf('STUDIO_CANCEL_SUPPORTED\n');
    end
    if ~isempty(fieldnames(simulation_profile))
        fprintf('Explicit simulation profile: %s (unqualified; diagnostic use only).\n',simulation_profile.SimulationMode);
    end
    matlab_version = version;
    installed_products = ver;
    platform = computer;
    save(fullfile(runFolder, "environment.mat"), "started_utc", ...
        "matlab_version", "installed_products", "platform", "config", "execution_options", "simulation_profile", "dependency_snapshot_requested");

    % Fresh export, never reuse an index.json from a previous campaign.
    studio_campaign_phase('requirements');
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
    studio_campaign_event('plan', struct('tests',height(selected),'work',sum(selected.sample_count)));
    if ~isempty(getenv('ENGINEERING_STUDIO_CONTROL'))
        for k = 1:height(selected)
            row = struct('test_id',char(selected.test_id(k)), 'title',char(selected.title(k)), ...
                'purpose',char(selected.purpose(k)), 'sample_count',selected.sample_count(k));
            fprintf('STUDIO_PLAN_TEST:%s\n',jsonencode(row));
        end
    end
    % Archive the static dependency index under the same evidence manifest.
    % Failure does not prevent verification, but blocks selective planning.
    dependency_snapshot_state = "SKIPPED";
    if dependency_snapshot_requested
        studio_campaign_phase('dependencies');
        dependency_snapshot_state = "UNAVAILABLE";
        try
            [dependencyIndex, ~, ~, dependencySeeds, dependencyAnalysis] = assess_test_dependencies(db);
            save(fullfile(runFolder, "dependencies.mat"), ...
                "dependencyIndex", "dependencySeeds", "dependencyAnalysis");
        catch ME
            warning("Engineering:DependencySnapshot", ...
                "Dependency snapshot unavailable: %s", ME.message);
            dependencyFile = fullfile(runFolder, "dependencies.mat");
            if isfile(dependencyFile), delete(dependencyFile); end
        end
    else
        fprintf('Dependency snapshot explicitly skipped. Selective reverification is unavailable for this run.\n');
    end
    % Keep the choice in hashed campaign metadata; absence of dependencies.mat
    % continues to block dependency-based historical planning.
    dependency_snapshot_state = string(dependency_snapshot_state);
    if isfile(fullfile(runFolder,"dependencies.mat")), dependency_snapshot_state="CAPTURED"; end
    studio_campaign_phase('execution');
    assert_saved_configuration();
    reports = cell(height(selected), 1);
    evidenceFiles = strings(height(selected), 1);
    completedTests = 0;
    try
        for i = 1:height(selected)
            studio_campaign_gate();
            studio_campaign_event('test_start', struct('index',i,'id',char(selected.test_id(i)), ...
                'samples',selected.sample_count(i)));
            studioTestTimer = tic;
            % Use generated filenames, not unvalidated requirement identifiers.
            evidenceFiles(i) = "tests/" + compose("test_%04d.mat", i);
            evidenceFile = fullfile(runFolder, evidenceFiles(i));
            reports{i} = run_test_case(db, selected.test_id(i), evidenceFile, execution_options);
            completedTests = i;
            studio_campaign_event('test_end', struct('index',i,'seconds',toc(studioTestTimer)));
        end

        studio_campaign_gate();
    catch ME
        if strcmp(ME.identifier,'Engineering:Campaign:Cancelled')
            % No final manifest, no latest report, no official verdicts.
            % Previously archived complete test files remain for diagnostics.
            record_cancellation(runFolder, completedTests, height(selected));
        end
        rethrow(ME);
    end
    studio_campaign_event('finalizing', struct());
    studio_campaign_phase('reports');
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
        "fullCampaign", "testIDs", "execution_options", "simulation_profile", ...
        "dependency_snapshot_requested", "dependency_snapshot_state", "-v7.3");
    writetable(testEvidence, fullfile(runFolder, "test_evidence.csv"));
    reportFile = export_verification_report(db, results, rvm, coverage, summary, ...
        fullfile(runFolder, "Verification_Report.xlsx"));

    % Do not finalize evidence if unsaved changes occurred during execution.
    assert_saved_configuration();
    studio_campaign_phase('manifest');
    capture_verification_provenance(root, runFolder, "finish", config);
    provenance = jsondecode(fileread(fullfile(runFolder, "manifest.json")));
    if string(provenance.source_state) ~= "UNCHANGED_CLEAN"
        warning("Engineering:EvidenceSourceState", ...
            "Evidence source state: %s. Not a clean Git baseline.", provenance.source_state);
    end

    % Keep the familiar latest report; failure here cannot erase evidence.
    latest = fullfile(folder, "Verification_Report.xlsx");
    if fullCampaign && isempty(fieldnames(simulation_profile))
        [ok, message] = copyfile(reportFile, latest, 'f');
        if ~ok
            warning("Engineering:LatestReport", "Could not refresh latest report: %s", message);
        end
    end
    fprintf("\nVerification campaign completed.\n");
    fprintf("Test cases executed: %d/%d\n", height(selected), height(db.tests));
    fprintf("PASS: %d, FAIL: %d, ERROR: %d\n", ...
        nnz(results.passed), nnz(results.status == "FAIL"), nnz(results.status == "ERROR"));
    fprintf("Evidence: %s\n", runFolder);
end

function record_cancellation(runFolder, completedTests, plannedTests)
    record = struct('schema_version',1,'state','CANCELLED', ...
        'completed_tests',completedTests,'planned_tests',plannedTests, ...
        'cancelled_utc',char(datetime('now','TimeZone','UTC','Format',"yyyy-MM-dd'T'HH:mm:ss.SSS'Z'")));
    filename = fullfile(runFolder,'cancelled.json');
    fid = fopen(filename,'w','n','UTF-8');
    assert(fid>=0,'Engineering:Campaign:CancellationRecordFailed','Cannot write cancellation record.');
    closeFile = onCleanup(@() fclose(fid)); %#ok<NASGU>
    payload = jsonencode(record);
    assert(fprintf(fid,'%s\n',payload)==strlength(string(payload))+1, ...
        'Engineering:Campaign:CancellationRecordFailed','Cannot write complete cancellation record.');
    fprintf('Cancelled evidence directory (incomplete): %s\n',runFolder);
end
