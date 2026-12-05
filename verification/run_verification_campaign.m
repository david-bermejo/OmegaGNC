function [results, db, rvm, coverage, summary] = run_verification_campaign()

    % Export the current requirements and test specification.
    export_requirements();

    project = currentProject;
    files = dir(fullfile(project.RootFolder, ...
        "generated", "requirements", "**", "index.json"));

    assert(numel(files) == 1, ...
        "Expected exactly one StrictDoc JSON export.");

    filename = fullfile(files(1).folder, files(1).name);
    db = import_requirements(filename);

    % Execute all declared simulation test cases.
    reports = cell(height(db.tests), 1);

    for i = 1:height(db.tests)
        reports{i} = run_test_case(db, db.tests.test_id(i));
    end

    if isempty(reports)
        % A specification without tests still has measurable planning gaps.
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

    % Summarize criterion evaluations (not formal requirement closure).
    fprintf("\nVerification campaign completed.\n");
    fprintf("Test cases: %d\n", height(db.tests));
    fprintf("Criteria evaluated: %d\n", height(results));
    fprintf("PASS: %d\n", nnz(results.passed));
    fprintf("FAIL: %d\n", nnz(results.status == "FAIL"));
    fprintf("ERROR: %d\n", nnz(results.status == "ERROR"));

    % Build traceability and coverage from the complete verification plan.
    rvm = build_rvm(db, results);
    [coverage, summary] = assess_coverage(db, rvm);
    disp(summary);

    filename = export_verification_report(db, results, rvm, coverage, summary);
    fprintf("Verification report: %s\n", filename);

end
