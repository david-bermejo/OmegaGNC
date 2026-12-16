function tests=test_scenario_context
    tests=functiontests(localfunctions);
end
function testSemanticProjection(testCase)
    db.tests=table(["T1";"T2"],["Verification";"Diagnostic"], ...
        'VariableNames',{'test_id','purpose'});
    db.criteria=table(["C1";"C2"],["R1";"R1"],["settling_time";"peak_torque"], ...
        ["<=";"<="],[6;15],["s";"N*m"], ...
        'VariableNames',{'criterion_id','requirement_id','metric','operator','limit','unit'});
    db.requirements=table("R1","Control performance",'VariableNames',{'requirement_id','title'});
    db.relations=table(["T1";"T2";"T1";"C1"],["C1";"C2";"C2";"R1"], ...
        ["Evaluates";"Evaluates";"Evaluates";"Verifies"], ...
        'VariableNames',{'source_id','target_id','role'});
    rows=scenario_verification_context(db,"T1");
    verifyEqual(testCase,[rows.criterion_id],["C1","C2"]);
    verifyEqual(testCase,[rows.requirement_id],["R1","R1"]);
    verifyEqual(testCase,[rows.limit],["6","15"]);
    rows=scenario_verification_context(db,"T2");
    verifyEqual(testCase,rows.purpose,"Diagnostic");
    verifyEqual(testCase,rows.criterion_id,"C2");
    verifyError(testCase,@()scenario_verification_context(db,"missing"),'Engineering:ScenarioContext:Test');
end
function testDispersionProjection(testCase)
    cfg.monte_carlo=[struct('path',"spacecraft.J",'distribution',"Uniform",'a',8,'b',12), ...
        struct('path',"initial.omega",'distribution',"Normal",'a',0,'b',0.01)];
    cfg.monte_carlo_correlation=[1 0.6;0.6 1];
    original=cfg; before=rng;
    rows=scenario_dispersion_summary(cfg);
    verifyEqual(testCase,[rows.path],["spacecraft.J","initial.omega"]);
    verifyEqual(testCase,[rows.index],["1","2"]);
    verifyEqual(testCase,[rows.distribution],["Uniform","Normal"]);
    verifyEqual(testCase,[rows.b],["12","0.01"]);
    verifyEqual(testCase,cfg,original);
    verifyEqual(testCase,rng,before);
    verifyEmpty(testCase,scenario_dispersion_summary(struct()));
end
