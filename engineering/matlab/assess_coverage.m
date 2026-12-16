function [coverage, summary] = assess_coverage(db, rvm)
%ASSESS_COVERAGE Direct automated verification coverage, not formal closure.
% Diagnostic checks are reported separately and retired requirements are
% excluded from aggregate active-requirement indicators.

    coverage = db.requirements(:, ["requirement_id", "title", ...
        "status", "category", "verification_method"]);
    coverage.Properties.VariableNames{3} = 'requirement_status';
    n = height(coverage);
    coverage.criteria = zeros(n,1);
    coverage.planned_criteria = zeros(n,1);
    coverage.planned_checks = zeros(n,1);
    coverage.executed_checks = zeros(n,1); % PASS or FAIL: valid verdict
    coverage.passed_checks = zeros(n,1);
    coverage.failed_checks = zeros(n,1);
    coverage.error_checks = zeros(n,1);
    coverage.diagnostic_checks = zeros(n,1);
    coverage.diagnostic_failures = zeros(n,1);
    coverage.verification_status = repmat("NOT_PLANNED", n,1);

    for i = 1:n
        rows = rvm(rvm.requirement_id == coverage.requirement_id(i), :);
        required = rows(rows.test_purpose == "Verification", :);
        diagnostic = rows(rows.test_purpose == "Diagnostic", :);
        verdict = required.check_status;

        coverage.criteria(i) = numel(unique( ...
            rows.criterion_id(rows.criterion_id ~= "")));
        coverage.planned_criteria(i) = numel(unique(required.criterion_id));
        coverage.planned_checks(i) = height(required);
        coverage.passed_checks(i) = nnz(verdict == "PASS");
        coverage.failed_checks(i) = nnz(verdict == "FAIL");
        coverage.error_checks(i) = nnz(verdict == "ERROR");
        coverage.executed_checks(i) = nnz(ismember(verdict,["PASS","FAIL"]));
        coverage.diagnostic_checks(i) = height(diagnostic);
        coverage.diagnostic_failures(i) = nnz(diagnostic.check_status == "FAIL");

        if coverage.requirement_status(i) == "Retired"
            status = "RETIRED";
        elseif isempty(required)
            status = "NOT_PLANNED";
        elseif any(verdict == "FAIL")
            status = "FAIL";
        elseif any(verdict == "ERROR")
            status = "ERROR";
        elseif coverage.planned_criteria(i) < coverage.criteria(i)
            status = "PARTIAL";
        elseif all(verdict == "NOT_RUN")
            status = "NOT_RUN";
        elseif any(verdict == "NOT_RUN")
            status = "PARTIAL";
        else
            status = "PASS";
        end
        coverage.verification_status(i) = status;
    end

    active = coverage.requirement_status ~= "Retired";
    a = coverage(active,:);
    checks = rvm(rvm.requirement_status ~= "Retired" & ...
        rvm.test_id ~= "", :);
    diagnostic = checks(checks.test_purpose == "Diagnostic", :);
    valid = ismember(checks.check_status, ["PASS","FAIL"]);
    diagValid = ismember(diagnostic.check_status, ["PASS","FAIL"]);
    fullyPlanned = a.criteria > 0 & a.planned_criteria == a.criteria;

    indicator = [
        "Active requirements with criteria"
        "Active requirements with verification tests"
        "Active requirements with all criteria planned"
        "Criteria with verification tests"
        "Verification checks attempted"
        "Verification checks with valid verdict"
        "Verification check pass rate (valid verdicts)"
        "Active requirements passing direct checks"
        "All planned checks attempted (incl. diagnostic)"
        "All planned checks with valid verdict"
        "All check pass rate (valid verdicts)"
        "Diagnostic check pass rate (valid verdicts)"
    ];
    numerator = [
        nnz(a.criteria > 0)
        nnz(a.planned_checks > 0)
        nnz(fullyPlanned)
        sum(a.planned_criteria)
        sum(a.executed_checks + a.error_checks)
        sum(a.executed_checks)
        sum(a.passed_checks)
        nnz(a.verification_status == "PASS")
        nnz(checks.check_status ~= "NOT_RUN")
        nnz(valid)
        nnz(checks.check_status == "PASS")
        nnz(diagnostic.check_status == "PASS")
    ];
    denominator = [
        height(a); height(a); height(a); sum(a.criteria);
        sum(a.planned_checks); sum(a.planned_checks); sum(a.executed_checks);
        height(a); height(checks); height(checks); nnz(valid); nnz(diagValid)
    ];
    percent = nan(size(numerator));
    defined = denominator > 0;
    percent(defined) = 100 * numerator(defined) ./ denominator(defined);
    summary = table(indicator, numerator, denominator, percent);
end
