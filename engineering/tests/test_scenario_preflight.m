function tests = test_scenario_preflight
    tests = functiontests(localfunctions);
end
function testInvalidSampler(testCase)
    t = definition(5);
    cfg = struct('x',1,'monte_carlo',struct('path',"x",'distribution',"Uniform",'a',2,'b',1));
    before = rng;
    rows = validate_test_scenario(t,cfg);
    verifyEqual(testCase,rng,before);
    verifyEqual(testCase,numel(rows),1);
    verifyEqual(testCase,rows(1).stage,"Sampling");
    verifyEqual(testCase,rows(1).status,"ERROR");
    verifyNotEmpty(testCase,char(rows(1).detail));
end
function testMissingAdapter(testCase)
    t = definition(1);
    before = rng;
    rows = validate_test_scenario(t,struct('x',1));
    verifyEqual(testCase,rng,before);
    verifyEqual(testCase,rows(1).status,"NOT APPLICABLE");
    verifyEqual(testCase,rows(2).stage,"Simulation input");
    verifyEqual(testCase,rows(2).status,"ERROR");
end
function testSampleThenRejectAdapter(testCase)
    t = definition(50);
    cfg = struct('x',1,'monte_carlo',struct('path',"x",'distribution',"Uniform",'a',0,'b',2));
    before = rng;
    rows = validate_test_scenario(t,cfg);
    verifyEqual(testCase,rng,before);
    verifyEqual(testCase,[rows.status],["COMPLETED" "ERROR" "ERROR"]);
    verifyEqual(testCase,[rows.stage],["Sampling" "Simulation input (draw 1)" "Simulation input (draw 2)"]);
end
function t = definition(n)
    t=table("TC-1","Nominal","studio_nonexistent_model_8421","unused",n,42,"studio_nonexistent_adapter_8421", ...
        'VariableNames',{'test_id','title','model','scenario','sample_count','seed','adapter'});
end
