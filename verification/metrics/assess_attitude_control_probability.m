function [metrics, units] = assess_attitude_control_probability(simOut,cfg)
%ASSESS_ATTITUDE_CONTROL_PROBABILITY Define the Bernoulli event for this test.
% This event definition is fixed for the test; changing it requires new
% evaluation, not just changing the population probability criterion.
    state = simOut.logsout.getElement("state").Values;
    assert(all(isfinite(state.angle.Data),'all') && ...
        all(isfinite(state.angle.Time),'all'), "Invalid attitude evidence.");
    [metrics,units] = assess_attitude_control(simOut,cfg);
    criterion = table("settling_time","<=",6,"s", ...
        'VariableNames',{'metric','operator','limit','unit'});
    % A non-settling response (NaN settling time) is a failed trial.
    report = verify_metrics(metrics,units,criterion);
    metrics.settling_success = report.passed(1);
    units.settling_success = "1";
end
