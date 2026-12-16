function cfg = fixture_scenario_inspection()
    cfg.initial.theta=rand();
    cfg.physical.mass=10;
    cfg.large=zeros(100,100);
    cfg.monte_carlo=[struct('path',"physical.mass",'distribution',"Normal",'a',10,'b',1), ...
        struct('path',"initial.theta",'distribution',"Normal",'a',0,'b',1)];
    cfg.monte_carlo_correlation=[1 0.6;0.6 1];
end
