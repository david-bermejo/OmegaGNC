function cfg = scenario_control_1Hz()

    cfg = scenario_nominal();
    cfg.timing.Ts_control = 1;

end
