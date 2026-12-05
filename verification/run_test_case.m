function report = run_test_case(db, testID)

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

    try
        % Load the scenario defined in StrictDoc.
        cfg = feval(char(test.scenario));

        % Configure and execute the simulation.
        simIn = Simulink.SimulationInput(test.model);

        simIn = setVariable(simIn, "scenario", cfg, ...
            Workspace=test.model);

        simIn = setModelParameter(simIn, ...
            StopTime=string(cfg.simulation.stop_time));

        simOut = sim(simIn);

        % Evaluate and verify the simulation results.
        [metrics, units] = feval(char(test.evaluator), simOut, cfg);

        report = verify_metrics(metrics, units, criteria);
        report.error_message = strings(height(report), 1);

    catch ME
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

    fprintf("Result: PASS=%d, FAIL=%d, ERROR=%d\n", ...
        nnz(report.status == "PASS"), nnz(report.status == "FAIL"), ...
        nnz(report.status == "ERROR"));

end
