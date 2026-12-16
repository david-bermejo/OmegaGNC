function tests = test_monte_carlo
    tests = functiontests(localfunctions);
end

function testReproducibleDraws(testCase)
    cfg = fixture_scenario_control_monte_carlo();
    previous = rng;
    [a, x, paths] = sample_monte_carlo(cfg, 50, 42);
    [b, y] = sample_monte_carlo(cfg, 50, 42);
    [~, z] = sample_monte_carlo(cfg, 50, 43);
    verifyEqual(testCase, x, y);
    verifyEqual(testCase, a, b);
    verifyFalse(testCase, isequal(x,z));
    verifyEqual(testCase, rng, previous);
    verifyEqual(testCase, paths, ["spacecraft.J","initial.omega"]);
    verifyTrue(testCase, all(x(:,1)>=8 & x(:,1)<=12));
    verifyTrue(testCase, all(abs(x(:,2))<=0.01));
    verifyEqual(testCase, a{1}.spacecraft.J, x(1,1));
    verifyEqual(testCase, a{1}.initial.omega, x(1,2));
    verifyEqual(testCase, a{1}.timing, cfg.timing);
    verifyFalse(testCase, isfield(a{1},'monte_carlo'));
end

function testNormalDistribution(testCase)
    cfg = fixture_scenario_nominal();
    cfg.monte_carlo = struct('path',"initial.omega",'distribution',"Normal",'a',0,'b',0.01);
    [~,a] = sample_monte_carlo(cfg, 100, 19);
    [~,b] = sample_monte_carlo(cfg, 100, 19);
    verifyEqual(testCase,a,b);
    verifyTrue(testCase,all(isfinite(a)));
    verifyGreaterThan(testCase,std(a),0);
end

function testNearestRankAndUnits(testCase)
    [m,u] = fixture(1:20);
    [metrics, units, samples] = aggregate_monte_carlo(m,u);
    verifyEqual(testCase,metrics.x_p50,10);
    verifyEqual(testCase,metrics.x_p95,19);
    verifyEqual(testCase,metrics.x_p99,20);
    verifyEqual(testCase,metrics.x_max,20);
    verifyEqual(testCase,metrics.x_mean,10.5);
    verifyEqual(testCase,units.x_p95,"s");
    verifyEqual(testCase,units.x_valid_fraction,"1");
    verifyEqual(testCase,samples.x,(1:20)');
end

function testNonfiniteValuesNotDropped(testCase)
    [m,u] = fixture([1 2 NaN]);
    [metrics,units] = aggregate_monte_carlo(m,u);
    verifyTrue(testCase,isnan(metrics.x_p95));
    verifyTrue(testCase,isnan(metrics.x_max));
    verifyEqual(testCase,metrics.x_valid_fraction,2/3);
    criteria = table("x_p95","<=",10,"s",'VariableNames',{'metric','operator','limit','unit'});
    report = verify_metrics(metrics,units,criteria);
    verifyEqual(testCase,report.status,"FAIL");
end

function testUnitsMismatchRejected(testCase)
    [m,u] = fixture([1 2]);
    u{2}.x = "rad";
    verifyError(testCase,@() aggregate_monte_carlo(m,u),'Engineering:MonteCarlo:MetricUnitMismatch');
end

function testDuplicateDispersionRejected(testCase)
    cfg = fixture_scenario_control_monte_carlo();
    cfg.monte_carlo(2) = cfg.monte_carlo(1);
    verifyError(testCase,@() sample_monte_carlo(cfg, 5, 42),'Engineering:MonteCarlo:DuplicateDispersion');
end

function testImportOptionalFields(testCase)
    req = struct('x_NODE_TYPE','REQUIREMENT','UID','R1','TITLE','Test', ...
        'STATEMENT','Test requirement','STATUS','Draft','CATEGORY','Performance', ...
        'VERIFICATION','Simulation');
    criterion = struct('x_NODE_TYPE','CRITERION','UID','C1','METRIC','x_p95', ...
        'OPERATOR','<=','LIMIT','8','UNIT','s', ...
        'RELATIONS',struct('TYPE','Parent','VALUE','R1','ROLE','Verifies'));
    nominal = struct('x_NODE_TYPE','TEST_CASE','UID','T1','TITLE','Test', ...
        'PURPOSE','Verification','MODEL','Example','SCENARIO','fixture_scenario_nominal', ...
        'EVALUATOR','assess_attitude_control', ...
        'RELATIONS',struct('TYPE','Parent','VALUE','C1','ROLE','Evaluates'));
    mc = nominal;
    mc.UID = 'T2'; mc.SAMPLES = '50'; mc.SEED = '42';
    filename = string(tempname)+".json";
    cleanup = onCleanup(@() delete(filename)); %#ok<NASGU>
    write_fixture(filename,{req,criterion,nominal,mc});
    db = import_requirements(filename);
    verifyEqual(testCase,db.tests.sample_count,[1;50]);
    verifyTrue(testCase,isnan(db.tests.seed(1)));
    verifyEqual(testCase,db.tests.seed(2),42);
    mc.SAMPLES = '1.5';
    write_fixture(filename,{req,criterion,nominal,mc});
    verifyError(testCase,@() import_requirements(filename),'Engineering:Requirements:InvalidSampleCount');
    mc.SAMPLES = '50'; mc.SEED = '-1';
    write_fixture(filename,{req,criterion,nominal,mc});
    verifyError(testCase,@() import_requirements(filename),'Engineering:Requirements:InvalidSeed');
    mc = rmfield(mc,'SEED'); mc.SAMPLES = '50';
    write_fixture(filename,{req,criterion,nominal,mc});
    verifyError(testCase,@() import_requirements(filename),'Engineering:Requirements:IncompleteSamplingDefinition');
end

function write_fixture(filename,nodes)
    doc = struct('TITLE','Test','NODES',{nodes});
    raw = struct('DOCUMENTS',doc);
    text = strrep(jsonencode(raw),'"x_NODE_TYPE"','"_NODE_TYPE"');
    file = fopen(filename,'w');
    assert(file>=0,"Unable to create fixture.");
    cleanup = onCleanup(@() fclose(file)); %#ok<NASGU>
    fwrite(file,text,'char');
end

function [m,u] = fixture(values)
    m = arrayfun(@(v) struct('x',v),values,'UniformOutput',false);
    u = repmat({struct('x',"s")},size(m));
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


function cfg = fixture_scenario_control_monte_carlo()
%SCENARIO_CONTROL_MONTE_CARLO Draft independent parameter dispersions.
    cfg = fixture_scenario_nominal();
    % Uniform: a = lower bound, b = upper bound.
    % Normal:  a = mean, b = standard deviation (unbounded).
    cfg.monte_carlo = [ ...
        struct('path', "spacecraft.J", 'distribution', "Uniform", ...
               'a', 8, 'b', 12), ...
        struct('path', "initial.omega", 'distribution', "Uniform", ...
               'a', -0.01, 'b', 0.01) ...
    ];
end

