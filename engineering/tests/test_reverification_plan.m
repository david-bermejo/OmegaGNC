function tests = test_reverification_plan
    tests = functiontests(localfunctions);
end

function testSelectiveScenario(testCase)
    [ids,index,audit,results] = fixture();
    audit.changed_files = "scenarios/slow.m";
    plan = build_reverification_plan(ids,index,index,audit,results,true);
    verifyEqual(testCase,plan.action,["REVIEW";"RUN"]);
end

function testSharedAndUnknownChanges(testCase)
    [ids,index,audit,results] = fixture();
    for file = ["scenarios/nominal.m","verification/verify_metrics.m","engineering/matlab/verify_metrics.m","engineering.toml","unknown.m"]
        audit.changed_files = file;
        plan = build_reverification_plan(ids,index,index,audit,results,true);
        verifyEqual(testCase,plan.action,["RUN";"RUN"]);
    end
end

function testRemovedDependency(testCase)
    [ids,index,audit,results] = fixture();
    audit.changed_files = "scenarios/slow.m";
    current = index(index.artifact ~= "scenarios/slow.m",:);
    plan = build_reverification_plan(ids,index,current,audit,results,true);
    verifyEqual(testCase,plan.action,["REVIEW";"RUN"]);
end

function testMissingHistoryAndError(testCase)
    [ids,index,audit,results] = fixture();
    plan = build_reverification_plan(ids,index,index,audit,results,false);
    verifyEqual(testCase,plan.action,["RUN";"RUN"]);
    results.status(2) = "ERROR";
    plan = build_reverification_plan(ids,index,index,audit,results,true);
    verifyEqual(testCase,plan.action,["REVIEW";"RUN"]);
end

function testSemanticAndEnvironment(testCase)
    [ids,index,audit,results] = fixture();
    audit.impact.candidate_tests = "TC-1";
    plan = build_reverification_plan(ids,index,index,audit,results,true);
    verifyEqual(testCase,plan.action,["RUN";"REVIEW"]);
    audit.matlab_environment = "CHANGED";
    plan = build_reverification_plan(ids,index,index,audit,results,true);
    verifyEqual(testCase,plan.action,["RUN";"RUN"]);
end

function testDerivedCachesAreNotSourceDependencies(testCase)
    [ids,index,audit,results] = fixture();
    cache = index(1,:);
    cache.artifact = "generated/cache/model.slxc";
    cache.file = cache.artifact;
    cache.scope = "Generated";
    cache.status = "DERIVED_CACHE";
    plan=build_reverification_plan(ids,[index;cache],index,audit,results,true);
    verifyEqual(testCase,plan.action,["REVIEW";"REVIEW"]);
    cache.status = "FOUND"; % Other generated dependencies remain conservative.
    plan=build_reverification_plan(ids,[index;cache],[index;cache],audit,results,true);
    verifyEqual(testCase,plan.action,["RUN";"REVIEW"]);
end

function [ids,index,audit,results] = fixture()
    ids = ["TC-1";"TC-2"];
    test_id = ids([1 2 2]);
    role = repmat("Scenario",3,1);
    entry_point = ["nominal";"slow";"slow"];
    artifact = ["scenarios/nominal.m";"scenarios/nominal.m";"scenarios/slow.m"];
    scope = repmat("Project",3,1);
    status = repmat("FOUND",3,1);
    file = artifact;
    index = table(test_id,role,entry_point,artifact,scope,status,file);
    audit = struct('status',"STALE",'integrity',"PASS", ...
        'matlab_environment',"MATCH",'original_source_state',"UNCHANGED_CLEAN", ...
        'tool_changes',strings(0,1),'changed_files',strings(0,1), ...
        'impact',struct('candidate_tests',strings(0,1)));
    results = table(ids,["PASS";"FAIL"], ...
        'VariableNames',{'test_id','status'});
end
