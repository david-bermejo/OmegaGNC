function tests = test_scenario_inspection
    tests=functiontests(localfunctions);
end
function testProjection(testCase)
    t=definition();
    saved=rng; cleanup=onCleanup(@() rng(saved)); %#ok<NASGU>
    rng(42,"twister"); expected=fixture_scenario_inspection(); rng(saved);
    report=inspect_test_scenario(t);
    verifyEqual(testCase,rng,saved);
    verifyEqual(testCase,report.test_id,"TC-1");
    verifyEqual(testCase,report.seed,"42");
    verifyEqual(testCase,report.sample_count,50);
    verifyEqual(testCase,report.scenario_source,string(which('fixture_scenario_inspection')));
    paths=[report.parameters.path];
    verifyEqual(testCase,str2double(report.parameters(paths=="initial.theta").preview),expected.initial.theta,"AbsTol",1e-12);
    verifyEqual(testCase,report.parameters(paths=="large").dimensions,"100 x 100");
    verifyEqual(testCase,report.parameters(paths=="large").preview,"(inspect in MATLAB)");
    verifyEqual(testCase,numel(report.uncertainties),9);
    paths=[report.uncertainties.path];
    verifyEqual(testCase,report.uncertainties(paths=="monte_carlo(1).distribution").preview,"Normal");
    verifyTrue(testCase,any(paths=="monte_carlo_correlation"));
    verifyEqual(testCase,inspect_test_scenario(t),report);
    decoded=jsondecode(jsonencode(report));
    verifyEqual(testCase,numel(decoded.parameters),3);
end
function testMissingScenario(testCase)
    t=definition();t.scenario="engineering_fixture_missing_scenario_9825";
    verifyError(testCase,@() inspect_test_scenario(t),'Engineering:ScenarioInspection:MissingScenario');
end
function testDeterministic(testCase)
    t=definition();t.sample_count=1;t.seed=NaN;
    before=rng;report=inspect_test_scenario(t);
    verifyEqual(testCase,rng,before);verifyEqual(testCase,report.seed,"Not declared");
    % Declaration inspection is not validation; even inconsistent MC metadata is visible.
    verifyEqual(testCase,numel(report.uncertainties),9);
end
function t=definition()
    t=table("TC-1","Nominal","Plant","fixture_scenario_inspection",50,42,"custom_adapter", ...
        'VariableNames',{'test_id','title','model','scenario','sample_count','seed','adapter'});
end
