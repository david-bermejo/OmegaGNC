function report = verify_metrics(metrics, units, criteria)

    report = criteria;

    n = height(criteria);

    report.value = nan(n, 1);
    report.passed = false(n, 1);
    report.numerical_tolerance = zeros(n, 1);
    report.status = repmat("FAIL", n, 1);

    % Double precision comparison policy: allow 16 ULPs at the
    % magnitude of the operands. This is not an engineering tolerance.
    numerical_ulps = 16;

    for i = 1:n

        name = criteria.metric(i);
        op = criteria.operator(i);
        limit = criteria.limit(i);

        % Validate metric existence
        assert(isfield(metrics, name), ...
            "Undefined metric: %s", name);

        assert(isfield(units, name), ...
            "Undefined unit: %s", name);

        % Validate units
        assert(string(units.(name)) == criteria.unit(i), ...
            "Unit mismatch for metric: %s", name);

        % Validate metric value
        value = metrics.(name);

        assert((isnumeric(value) || islogical(value)) ...
            && isscalar(value) && isreal(value), ...
            "Metric must be a real scalar: %s", name);

        assert(isfinite(limit) && isreal(limit), ...
            "Invalid acceptance limit: %s", name);

        % Numerical equivalence (double precision only).
        % Keep logical and integer comparisons exact.
        tolerance = 0;
        equivalent = value == limit;

        if isa(value, "double") && isa(limit, "double") ...
                && isfinite(value)
            tolerance = numerical_ulps * ...
                eps(max(abs(value), abs(limit)));
            equivalent = abs(value - limit) <= tolerance;
        end

        % Evaluate acceptance criterion
        switch op

            case "<="
                passed = (value < limit) || equivalent;

            case ">="
                passed = (value > limit) || equivalent;

            case "<"
                passed = (value < limit) && ~equivalent;

            case ">"
                passed = (value > limit) && ~equivalent;

            case "=="
                passed = equivalent;

            case "~="
                passed = ~equivalent;

            otherwise
                error("Unsupported operator: %s", op);

        end

        % Invalid measurements cannot pass
        passed = isfinite(value) && passed;

        % Store verification result
        report.value(i) = value;
        report.numerical_tolerance(i) = tolerance;
        report.passed(i) = passed;

        if passed
            report.status(i) = "PASS";
        end

    end

end
