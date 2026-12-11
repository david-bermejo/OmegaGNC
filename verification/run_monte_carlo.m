function [metrics, units, mc] = run_monte_carlo(test, cfg)
%RUN_MONTE_CARLO Execute sampled configurations serially, retaining evidence.
% Called by run_test_case. No PCT, Statistics Toolbox, or model modifications.
    metrics = struct(); units = struct();
    count = test.sample_count;
    [configs, draws, parameters] = sample_monte_carlo(cfg,count,test.seed);
    mc = struct();
    mc.sample_count = count;
    mc.seed = test.seed;
    mc.generator = "mt19937ar / Inversion";
    mc.parameters = parameters;
    mc.draws = draws;
    mc.configs = configs;
    mc.status = repmat("NOT_RUN",count,1);
    mc.error_details = strings(count,1);
    mc.simOut = cell(count,1);
    mc.metrics = cell(count,1);
    mc.units = cell(count,1);
    mc.random_state = cell(count,1);
    mc.samples = table();
    % The global MATLAB RNG is controlled separately from parameter sampling.
    saved_rng = rng;
    restore_rng = onCleanup(@() rng(saved_rng)); %#ok<NASGU>
    rng(test.seed,"twister");
    for i = 1:count
        fprintf("Monte Carlo %s: sample %d/%d\n",test.test_id,i,count);
        sample = configs{i};
        mc.random_state{i} = rng;
        try
            simIn = Simulink.SimulationInput(test.model);
            simIn = setVariable(simIn,"scenario",sample,Workspace=test.model);
            simIn = setModelParameter(simIn,StopTime=string(sample.simulation.stop_time));
            mc.simOut{i} = sim(simIn);
            [mc.metrics{i},mc.units{i}] = feval(char(test.evaluator),mc.simOut{i},sample);
            mc.status(i) = "OK";
        catch ME
            mc.status(i) = "ERROR";
            mc.error_details(i) = string(getReport(ME,'extended','hyperlinks','off'));
            warning("OmegaGNC:MonteCarloSample", "%s sample %d: %s",test.test_id,i,ME.message);
        end
    end
    if all(mc.status == "OK")
        try
            [metrics,units,mc.samples] = aggregate_monte_carlo(mc.metrics,mc.units);
        catch ME
            % Preserve the full sample evidence even when aggregation fails.
            mc.aggregation_error = string(getReport(ME,'extended','hyperlinks','off'));
        end
    end
end
