function tests=test_live_specification
    tests=functiontests(localfunctions);
end
function testProjection(testCase)
    folder=tempname; mkdir(folder); cleanup=onCleanup(@() rmdir(folder,'s')); %#ok<NASGU>
    db.requirements=table("R1","Attitude","Track the reference.","Draft","Performance","Simulation","Control", ...
        'VariableNames',{'requirement_id','title','statement','status','category','verification_method','document'});
    db.criteria=table("C1","error","<=",1,"rad","Control","R1", ...
        'VariableNames',{'criterion_id','metric','operator','limit','unit','document','requirement_id'});
    db.tests=table(["T1";"T2"],["Nominal";"Diagnostic"],["Verification";"Diagnostic"], ...
        ["Plant";"Plant"],["nominal";"degraded"],["evaluate";"evaluate"],["Tests";"Tests"],[1;1],[NaN;NaN], ...
        'VariableNames',{'test_id','title','purpose','model','scenario','evaluator','document','sample_count','seed'});
    db.design=table("D1","Controller","SimulinkModel","Controller.slx","Design", ...
        'VariableNames',{'design_id','title','type','artifact','document'});
    db.relations=table(["C1";"T1";"T2";"D1"],["R1";"C1";"C1";"R1"],["Verifies";"Evaluates";"Evaluates";"AllocatedFrom"], ...
        'VariableNames',{'source_id','target_id','role'});
    original=db; export_live_specification(db,folder);
    verifyTrue(testCase,isequaln(db,original));
    data=jsondecode(fileread(fullfile(folder,'live_specification.json')));
    verifyEqual(testCase,data.schema_version,1);verifyEqual(testCase,numel(data.entities),5);verifyEqual(testCase,numel(data.relations),4);
    ids=string({data.entities.uid});verifyEqual(testCase,sort(ids),sort(["R1","C1","T1","T2","D1"]));
    verifyEqual(testCase,string(data.entities(ids=="T2").status),"Diagnostic");
    verifyFalse(testCase,isfield(data,'verdicts'));
    for key=string(fieldnames(db))', rows=db.(key); db.(key)=rows([],:); end
    export_live_specification(db,folder); data=jsondecode(fileread(fullfile(folder,'live_specification.json')));
    verifyEmpty(testCase,data.entities);verifyEmpty(testCase,data.relations);
end
