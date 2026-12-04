periods = [0.01 0.1 0.2 0.5 1];

results = table();

for Ts = periods

    cfg = scenario_nominal();
    cfg.timing.Ts_control = Ts;

    simIn = Simulink.SimulationInput("GNC_Simulator");

    simIn = setVariable(simIn, "scenario", cfg, ...
        Workspace="GNC_Simulator");

    simIn = setModelParameter(simIn, ...
        StopTime=string(cfg.simulation.stop_time));

    simOut = sim(simIn);

    metrics = assess_attitude_control(simOut, cfg);
    metrics.sample_time = Ts;

    results = [results; struct2table(metrics)];

end

disp(results)