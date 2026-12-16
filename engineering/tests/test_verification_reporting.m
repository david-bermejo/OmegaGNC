function tests = test_verification_reporting
    tests = functiontests(localfunctions);
end

function testDiagnosticDoesNotCloseOrFailRequirements(t)
    [db, results] = fixture();
    rvm = build_rvm(db, results);
    [coverage, summary] = assess_coverage(db, rvm);
    verifyEqual(t, coverage.verification_status, ...
        ["PASS"; "NOT_PLANNED"; "NOT_PLANNED"]);
    verifyEqual(t, coverage.diagnostic_failures, [1; 0; 0]);
    verifyEqual(t, height(rvm), 4);
    verifyEqual(t, summary.numerator(8), 1);
    verifyEqual(t, summary.denominator(8), 3);
end

function testMissingRequiredVerdict(t)
    [db, results] = fixture();
    results(1,:) = [];
    [coverage, ~] = assess_coverage(db, build_rvm(db, results));
    verifyEqual(t, coverage.verification_status(1), "NOT_RUN");
    verifyEqual(t, coverage.executed_checks(1), 0);
end

function testRequiredFailure(t)
    [db, results] = fixture();
    results.status(1) = "FAIL";
    results.passed(1) = false;
    [coverage, ~] = assess_coverage(db, build_rvm(db, results));
    verifyEqual(t, coverage.verification_status(1), "FAIL");
end

function testExecutionError(t)
    [db, results] = fixture();
    results.status(1) = "ERROR";
    results.passed(1) = false;
    results.value(1) = NaN;
    [coverage, summary] = assess_coverage(db, build_rvm(db, results));
    verifyEqual(t, coverage.verification_status(1), "ERROR");
    verifyEqual(t, coverage.error_checks(1), 1);
    verifyEqual(t, summary.numerator(5), 1); % attempted
    verifyEqual(t, summary.numerator(6), 0); % valid verdict
end

function testUnplannedAdditionalCriterion(t)
    [db, results] = fixture();
    db.criteria.requirement_id(2) = "R1";
    [coverage, ~] = assess_coverage(db, build_rvm(db, results));
    verifyEqual(t, coverage.verification_status(1), "PARTIAL");
end

function testRetiredExcluded(t)
    [db, results] = fixture();
    db.requirements.status(3) = "Retired";
    [coverage, summary] = assess_coverage(db, build_rvm(db, results));
    verifyEqual(t, coverage.verification_status(3), "RETIRED");
    verifyEqual(t, summary.denominator(8), 2);
end

function testDiagnosticOnlyIsNotPlanned(t)
    [db, results] = fixture();
    db.tests.purpose(1) = "Diagnostic";
    [coverage, ~] = assess_coverage(db, build_rvm(db, results));
    verifyEqual(t, coverage.verification_status(1), "NOT_PLANNED");
    verifyEqual(t, coverage.planned_checks(1), 0);
end

function testMultipleRequiredChecks(t)
    [db, results] = fixture();
    db.tests.purpose(2) = "Verification";
    [coverage, ~] = assess_coverage(db, build_rvm(db, results));
    verifyEqual(t, coverage.verification_status(1), "FAIL");
    verifyEqual(t, coverage.planned_checks(1), 2);
    results(2,:) = [];
    [coverage, ~] = assess_coverage(db, build_rvm(db, results));
    verifyEqual(t, coverage.verification_status(1), "PARTIAL");
end

function testNoExecutionResults(t)
    [db, ~] = fixture();
    rvm = build_rvm(db, table());
    [coverage, ~] = assess_coverage(db, rvm);
    verifyEqual(t, coverage.verification_status(1), "NOT_RUN");
    verifyEqual(t, nnz(rvm.check_status == "NOT_RUN"), 2);
end

function testNoTestsDefined(t)
    [db, ~] = fixture();
    db.tests = db.tests([], :);
    db.relations = db.relations([], :);
    [coverage, summary] = assess_coverage(db, build_rvm(db, table()));
    verifyEqual(t, coverage.verification_status, repmat("NOT_PLANNED",3,1));
    verifyTrue(t, isnan(summary.percent(6)));
end

function [db, results] = fixture()
    db.requirements = table(["R1";"R2";"R3"], ...
        ["First";"Second";"Third"], repmat("Draft",3,1), ...
        repmat("Performance",3,1), repmat("Simulation",3,1), ...
        'VariableNames', {'requirement_id','title','status', ...
        'category','verification_method'});
    db.criteria = table(["C1";"C2"], ["R1";"R2"], ...
        ["metric1";"metric2"], repmat("<=",2,1), [1;1], ...
        repmat("s",2,1), 'VariableNames', ...
        {'criterion_id','requirement_id','metric','operator','limit','unit'});
    db.tests = table(["T1";"T2"], ["Verification";"Diagnostic"], ...
        'VariableNames', {'test_id','purpose'});
    db.relations = table(["T1";"T2"], ["C1";"C1"], ...
        repmat("Evaluates",2,1), ...
        'VariableNames', {'source_id','target_id','role'});
    results = db.criteria([1;1],:);
    results.test_id = ["T1";"T2"];
    results.value = [0;2];
    results.numerical_tolerance = [0;0];
    results.status = ["PASS";"FAIL"];
    results.passed = [true;false];
end
