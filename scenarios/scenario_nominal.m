function cfg = scenario_nominal()

    % Spacecraft physical properties
    cfg.spacecraft.J = 10;
    
    % Initial conditions
    cfg.initial.theta = 0;
    cfg.initial.omega = 0;
    
    % Control parameters
    cfg.control.Kp = 10;
    cfg.control.Kd = 20;
    
    % Execution timing
    cfg.timing.Ts_control = 0.1;
    
    % Reference command
    cfg.reference.initial = 0;
    cfg.reference.final = 1;
    cfg.reference.step_time = 1;
    
    % Simulation
    cfg.simulation.stop_time = 100;

end