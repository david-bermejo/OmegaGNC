function cfg = scenario_control_correlated()
%SCENARIO_CONTROL_CORRELATED Draft jointly Gaussian initial-state error model.
    cfg = scenario_nominal();
    cfg.monte_carlo = [ ...
        struct('path',"initial.theta",'distribution',"Normal",'a',0,'b',0.005), ...
        struct('path',"initial.omega",'distribution',"Normal",'a',0,'b',0.01) ...
    ];
    % Rows and columns follow cfg.monte_carlo order. The covariance is
    % diag([0.005 0.01])*correlation*diag([0.005 0.01]).
    cfg.monte_carlo_correlation = [1 0.6; 0.6 1];
end
