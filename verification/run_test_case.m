function report = run_test_case(db, testID, evidenceFile)

    testID = string(testID);

    % Retrieve the test definition and associated criteria.
    test = db.tests(db.tests.test_id == testID, :);

    assert(height(test) == 1, ...
        "Invalid test case: %s", testID);

    links = db.relations( ...
        db.relations.source_id == testID & ...
        db.relations.role == "Evaluates", :);

    criteria = db.criteria( ...
        ismember(db.criteria.criterion_id, links.target_id), :);

    assert(~isempty(criteria), ...
        "Test case has no acceptance criteria.");

    assert(height(criteria) == height(links), ...
        "Invalid or duplicate criterion links: %s", testID);

    fprintf("\nRunning %s: %s\n", test.test_id, test.title);

    % Initialize evidence so failed tests also have a record.
    cfg = [];
    simOut = [];
    metrics = [];
    units = [];
    error_details = "";
    monte_carlo = [];
    random_state = rng;
    started_utc = datetime("now", TimeZone="UTC");

    try
        % Keep deterministic tests unchanged. Monte Carlo has an explicit
        % sample count and seed declared in the test specification.
        isMC = test.sample_count > 1;
        if isMC
            saved_rng = rng;
            restore_rng = onCleanup(@() rng(saved_rng)); %#ok<NASGU>
            rng(test.seed, "twister");
        end
        cfg = feval(char(test.scenario));

        if isMC
            [metrics, units, monte_carlo] = run_monte_carlo(test, cfg);
            % Keep all attempted samples, including errors, in the MAT file.
            assert(all(monte_carlo.status == "OK"), ...
                "Monte Carlo execution incomplete: %d/%d samples succeeded.", ...
                nnz(monte_carlo.status == "OK"), test.sample_count);
            if isfield(monte_carlo, "aggregation_error")
                error("OmegaGNC:MonteCarloAggregation", "%s", monte_carlo.aggregation_error);
            end
        else
            assert(~isfield(cfg, "monte_carlo"), ...
                "Scenario contains dispersions but test does not declare SAMPLES and SEED.");
            simIn = Simulink.SimulationInput(test.model);
            simIn = setVariable(simIn, "scenario", cfg, Workspace=test.model);
            simIn = setModelParameter(simIn, StopTime=string(cfg.simulation.stop_time));
            simOut = sim(simIn);
            [metrics, units] = feval(char(test.evaluator), simOut, cfg);
        end

        report = verify_metrics(metrics, units, criteria);
        report.error_message = strings(height(report), 1);

    catch ME
        error_details = string(getReport(ME, "extended", "hyperlinks", "off"));
        % Execution/configuration errors are not requirement failures.
        report = criteria;
        n = height(criteria);
        report.value = nan(n, 1);
        report.passed = false(n, 1);
        report.numerical_tolerance = nan(n, 1);
        report.status = repmat("ERROR", n, 1);
        report.error_message = repmat(string(ME.message), n, 1);
        warning("OmegaGNC:TestExecutionError", "%s: %s", ...
            testID, ME.message);
    end

    report.test_id = repmat(testID, height(report), 1);

    finished_utc = datetime("now", TimeZone="UTC");

    % Keep storage errors separate from simulation/criterion errors.
    if nargin >= 3 && strlength(string(evidenceFile)) > 0
        save(evidenceFile, "test", "cfg", "simOut", "metrics", ...
            "units", "report", "error_details", "random_state", ...
            "started_utc", "finished_utc", "monte_carlo", "-v7.3");
    end

    fprintf("Result: PASS=%d, FAIL=%d, ERROR=%d\n", ...
        nnz(report.status == "PASS"), nnz(report.status == "FAIL"), ...
        nnz(report.status == "ERROR"));

end
