cfg = scenario_nominal();

cfg.spacecraft.J = 20;
cfg.control.Kp = 15;

simIn = Simulink.SimulationInput("GNC_Simulator");

simIn = setVariable(simIn, "scenario", cfg, ...
    Workspace="GNC_Simulator");

simIn = setModelParameter(simIn, ...
    StopTime=string(cfg.simulation.stop_time));

simOut = sim(simIn);