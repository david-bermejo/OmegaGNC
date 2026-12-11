function [metrics, units, samples] = aggregate_monte_carlo(sampleMetrics, sampleUnits)
%AGGREGATE_MONTE_CARLO Reduce scalar metrics using explicit sample statistics.
% Nearest rank Pq = sorted sample ceil(q*N). No interpolation or NaN omission.
% Any nonfinite sample invalidates that metric's aggregates (except valid_fraction).
    n = numel(sampleMetrics);
    assert(iscell(sampleMetrics) && iscell(sampleUnits) && n >= 2 && ...
        numel(sampleUnits)==n, "Invalid Monte Carlo observations.");
    names = fieldnames(sampleMetrics{1});
    assert(~isempty(names), "No sample metrics.");
    metrics = struct(); units = struct();
    samples = array2table(nan(n,numel(names)),'VariableNames',names);
    for i = 1:n
        assert(isstruct(sampleMetrics{i}) && isscalar(sampleMetrics{i}) && ...
            isequal(sort(fieldnames(sampleMetrics{i})),sort(names)), "Metric schema changed.");
        assert(isstruct(sampleUnits{i}) && isscalar(sampleUnits{i}) && ...
            isequal(sort(fieldnames(sampleUnits{i})),sort(names)), "Unit schema changed.");
    end
    suffixes = ["mean","std","min","max","p50","p95","p99","valid_fraction"];
    for j = 1:numel(names)
        name = names{j};
        unit = string(sampleUnits{1}.(name));
        assert(isscalar(unit) && ~ismissing(unit) && strlength(unit)>0, "Invalid metric unit.");
        x = nan(n,1);
        isEvent = islogical(sampleMetrics{1}.(name));
        if isEvent
            assert(unit=="1", 'Engineering:MonteCarlo:InvalidEventUnit', "Logical event must be dimensionless: %s",name);
        end
        for i = 1:n
            value = sampleMetrics{i}.(name);
            assert((isnumeric(value)||islogical(value)) && isscalar(value) && isreal(value), ...
                "Metric must be a real scalar: %s",name);
            assert(islogical(value)==isEvent, 'Engineering:MonteCarlo:MetricTypeMismatch', "Metric logical type changed: %s",name);
            assert(isequal(string(sampleUnits{i}.(name)),unit), 'Engineering:MonteCarlo:MetricUnitMismatch', "Metric unit changed: %s",name);
            x(i) = double(value);
        end
        samples.(name) = x;
        valid = isfinite(x);
        values = [nan(1,7), nnz(valid)/n];
        if all(valid)
            y = sort(x);
            values(1:7) = [mean(x),std(x,0),min(x),max(x), ...
                y(ceil(0.50*n)),y(ceil(0.95*n)),y(ceil(0.99*n))];
        end
        for k = 1:numel(suffixes)
            field = char(string(name)+"_"+suffixes(k));
            assert(isvarname(field) && ~isfield(metrics,field), "Invalid aggregate metric: %s",field);
            metrics.(field) = values(k);
            units.(field) = unit;
            if suffixes(k) == "valid_fraction", units.(field) = "1"; end
        end
        % Only explicitly logical scalar metrics are Bernoulli events.
        % A numeric 0/1 metric is not implicitly treated as an event.
        if isEvent
            k = nnz(x);
            eventSuffixes = ["success_count","trial_count","probability", ...
                "probability_lcb90","probability_lcb95","probability_lcb99"];
            eventValues = [k,n,k/n,binomial_lower_bound(k,n,0.90), ...
                binomial_lower_bound(k,n,0.95),binomial_lower_bound(k,n,0.99)];
            for jEvent = 1:numel(eventSuffixes)
                field = char(string(name)+"_"+eventSuffixes(jEvent));
                assert(isvarname(field) && ~isfield(metrics,field), ...
                    "Invalid event metric: %s",field);
                metrics.(field) = eventValues(jEvent);
                units.(field) = "1";
            end
        end
    end
end
