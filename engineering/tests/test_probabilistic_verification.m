function tests = test_probabilistic_verification
    tests = functiontests(localfunctions);
end

function testCorrelatedDraws(testCase)
    cfg = fixture_scenario_control_correlated();
    previous = rng;
    [configs,x,paths] = sample_monte_carlo(cfg,5000,43);
    [~,y] = sample_monte_carlo(cfg,5000,43);
    verifyEqual(testCase,x,y);
    verifyEqual(testCase,rng,previous);
    verifyEqual(testCase,paths,["initial.theta","initial.omega"]);
    r = corrcoef(x);
    verifyEqual(testCase,r(1,2),0.6,'AbsTol',0.05);
    verifyEqual(testCase,std(x,0,1),[0.005 0.01],'RelTol',0.06);
    verifyEqual(testCase,configs{1}.initial.theta,x(1,1));
    verifyEqual(testCase,configs{1}.initial.omega,x(1,2));
    verifyFalse(testCase,isfield(configs{1},'monte_carlo_correlation'));
end

function testInvalidCorrelation(testCase)
    cfg = fixture_scenario_control_correlated();
    invalid = {[1 0.3;0.6 1],[1 1;1 1],[1 1.1;1.1 1],[2 0.6;0.6 1],eye(3)};
    for i=1:numel(invalid)
        cfg.monte_carlo_correlation = invalid{i};
        verifyError(testCase,@() sample_monte_carlo(cfg,5,43),'Engineering:MonteCarlo:InvalidCorrelation');
    end
    cfg = fixture_scenario_control_correlated();
    cfg.monte_carlo(2).distribution = "Uniform";
    verifyError(testCase,@() sample_monte_carlo(cfg,5,43),'Engineering:MonteCarlo:IncompatibleDistribution');
end

function testExactConfidenceBounds(testCase)
    verifyEqual(testCase,binomial_lower_bound(0,60,0.95),0);
    verifyEqual(testCase,binomial_lower_bound(60,60,0.95),0.9512970866899025,'AbsTol',1e-12);
    verifyEqual(testCase,binomial_lower_bound(59,60,0.95),0.9233600050654955,'AbsTol',1e-12);
    verifyEqual(testCase,binomial_lower_bound(99,100,0.95),0.9534401885464611,'AbsTol',1e-12);
    verifyLessThan(testCase,binomial_lower_bound(50,50,0.95),0.95);
    verifyGreaterThanOrEqual(testCase,binomial_lower_bound(59,59,0.95),0.95);
end

function testBernoulliAggregation(testCase)
    [m,u] = fixture(true(1,60));
    [metrics,units,samples] = aggregate_monte_carlo(m,u);
    verifyEqual(testCase,metrics.success_success_count,60);
    verifyEqual(testCase,metrics.success_trial_count,60);
    verifyEqual(testCase,metrics.success_probability,1);
    verifyEqual(testCase,metrics.success_probability_lcb95,0.9512970866899025,'AbsTol',1e-12);
    verifyGreaterThan(testCase,metrics.success_probability_lcb90,metrics.success_probability_lcb95);
    verifyLessThan(testCase,metrics.success_probability_lcb99,metrics.success_probability_lcb95);
    verifyEqual(testCase,units.success_probability_lcb95,"1");
    verifyEqual(testCase,samples.success,ones(60,1));
    criterion = table("success_probability_lcb95",">=",0.95,"1", ...
        'VariableNames',{'metric','operator','limit','unit'});
    report = verify_metrics(metrics,units,criterion);
    verifyEqual(testCase,report.status,"PASS");
    m{end}.success = false;
    [metrics,units] = aggregate_monte_carlo(m,u);
    report = verify_metrics(metrics,units,criterion);
    verifyEqual(testCase,report.status,"FAIL");
end

function testNumericMetricsNotEvents(testCase)
    [m,u] = fixture([0 1]);
    metrics = aggregate_monte_carlo(m,u);
    verifyFalse(testCase,isfield(metrics,'success_probability'));
    m{1}.success = false;
    verifyError(testCase,@() aggregate_monte_carlo(m,u),'Engineering:MonteCarlo:MetricTypeMismatch');
end

function testEventUnitValidation(testCase)
    [m,u] = fixture([true false]);
    u{1}.success = "s"; u{2}.success = "s";
    verifyError(testCase,@() aggregate_monte_carlo(m,u),'Engineering:MonteCarlo:InvalidEventUnit');
end

function [m,u] = fixture(values)
    m = arrayfun(@(v) struct('success',v),values,'UniformOutput',false);
    u = repmat({struct('success',"1")},size(m));
end


function cfg = fixture_scenario_nominal()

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


function cfg = fixture_scenario_control_correlated()
%SCENARIO_CONTROL_CORRELATED Draft jointly Gaussian initial-state error model.
    cfg = fixture_scenario_nominal();
    cfg.monte_carlo = [ ...
        struct('path',"initial.theta",'distribution',"Normal",'a',0,'b',0.005), ...
        struct('path',"initial.omega",'distribution',"Normal",'a',0,'b',0.01) ...
    ];
    % Rows and columns follow cfg.monte_carlo order. The covariance is
    % diag([0.005 0.01])*correlation*diag([0.005 0.01]).
    cfg.monte_carlo_correlation = [1 0.6; 0.6 1];
end

