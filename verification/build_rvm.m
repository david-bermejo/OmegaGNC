function rvm = build_rvm(db, results)
%BUILD_RVM One row per planned criterion/test pair, plus uncovered items.
% Results must belong to the supplied requirements snapshot.

    rvm = table('Size', [0 15], ...
        'VariableTypes', {'string','string','string','string', ...
        'string','string','string','string','string','double', ...
        'string','double','double','string','string'}, ...
        'VariableNames', {'requirement_id','requirement_title', ...
        'requirement_status','verification_method','criterion_id', ...
        'test_id','test_purpose','metric','operator','limit','unit', ...
        'value','numerical_tolerance','check_status','error_message'});

    links = db.relations(db.relations.role == "Evaluates", :);
    assert(height(unique(links)) == height(links), ...
        "Duplicate verification plan links.");
    assert(all(ismember(links.source_id, db.tests.test_id)) && ...
        all(ismember(links.target_id, db.criteria.criterion_id)), ...
        "Invalid verification plan links.");

    used = false(height(results), 1);
    if ~isempty(results)
        assert(all(ismember(results.status, ["PASS","FAIL","ERROR"])), ...
            "Unexpected execution status.");
        assert(height(unique(results(:, ["test_id","criterion_id"]))) ...
            == height(results), "Duplicate execution results.");
    end

    for i = 1:height(db.requirements)
        req = db.requirements(i,:);
        criteria = db.criteria(db.criteria.requirement_id == ...
            req.requirement_id, :);

        if isempty(criteria)
            append_row(req, "", "", "", "", "", NaN, "", ...
                NaN, NaN, "NOT_PLANNED", "");
        end

        for j = 1:height(criteria)
            c = criteria(j,:);
            testIDs = links.source_id(links.target_id == c.criterion_id);
            hasVerificationTest = false;

            for k = 1:numel(testIDs)
                test = db.tests(db.tests.test_id == testIDs(k), :);
                assert(height(test) == 1, "Invalid test identifier.");
                hasVerificationTest = hasVerificationTest || ...
                    test.purpose == "Verification";

                status = "NOT_RUN";
                value = NaN;
                tolerance = NaN;
                message = "";
                if ~isempty(results)
                    idx = find(results.test_id == test.test_id & ...
                        results.criterion_id == c.criterion_id);
                    if ~isempty(idx)
                        r = results(idx,:);
                        assert(r.requirement_id == req.requirement_id && ...
                            r.metric == c.metric && r.operator == c.operator && ...
                            r.limit == c.limit && r.unit == c.unit, ...
                            "Result does not match criterion: %s", c.criterion_id);
                        assert(r.passed == (r.status == "PASS"), ...
                            "Inconsistent result status.");
                        status = r.status;
                        value = r.value;
                        tolerance = r.numerical_tolerance;
                        if ismember("error_message", string(results.Properties.VariableNames))
                            message = r.error_message;
                        end
                        used(idx) = true;
                    end
                end

                append_row(req, c.criterion_id, test.test_id, ...
                    test.purpose, c.metric, c.operator, c.limit, c.unit, ...
                    value, tolerance, status, message);
            end

            % A diagnostic test alone cannot satisfy verification planning.
            if ~hasVerificationTest
                append_row(req, c.criterion_id, "", "", c.metric, ...
                    c.operator, c.limit, c.unit, NaN, NaN, "NOT_PLANNED", "");
            end
        end
    end

    assert(all(used), "Execution results contain unplanned checks.");

    function append_row(req, criterion, test, purpose, metric, op, ...
            limit, unit, value, tolerance, status, message)
        rvm(end+1,:) = {req.requirement_id, req.title, req.status, ...
            req.verification_method, criterion, test, purpose, ...
            metric, op, limit, unit, value, tolerance, status, message};
    end
end
