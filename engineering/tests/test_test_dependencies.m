function tests = test_test_dependencies
    tests = functiontests(localfunctions);
end

function testTransitiveAndSharedDependencies(testCase)
    root = string(tempname);
    mkdir(root);
    cleanup = onCleanup(@() rmdir(root,'s')); %#ok<NASGU>
    names = fullfile(root,["sim.slx";"controller.slx";"config.sldd"; ...
        "interfaces.sldd";"nominal.m";"slow.m";"eval.m"]);
    for i = 1:numel(names)
        fid = fopen(names(i),'w'); assert(fid >= 0); fclose(fid);
    end
    G = digraph([1 2 3 6],[2 3 4 5],[],cellstr(names));
    test_id = ["TC-1";"TC-1";"TC-1";"TC-2";"TC-2";"TC-2"];
    role = repmat(["Model";"Scenario";"Evaluator"],2,1);
    file = names([1 5 7 1 6 7]);
    entry_point = file;
    seeds = table(test_id,role,entry_point,file);
    index = build_test_dependency_index(G,seeds,root);
    verifyTrue(testCase,all(index.status == "FOUND"));
    verifyEqual(testCase,find_dependency_impact(index,"interfaces.sldd"), ...
        ["TC-1";"TC-2"]);
    verifyEqual(testCase,find_dependency_impact(index,"slow.m"),"TC-2");
    verifyEqual(testCase,find_dependency_impact(index,"nominal.m"), ...
        ["TC-1";"TC-2"]);
    verifyEmpty(testCase,find_dependency_impact(index,"unrelated.m"));
end

function testMissingAndUnindexedEntries(testCase)
    root = string(tempname);
    mkdir(root);
    cleanup = onCleanup(@() rmdir(root,'s')); %#ok<NASGU>
    file = fullfile(root,"existing.m");
    fid = fopen(file,'w'); assert(fid >= 0); fclose(fid);
    G = digraph();
    test_id = ["TC-1";"TC-2"];
    role = ["Scenario";"Scenario"];
    entry_point = ["existing";"missing"];
    file = [file; ""];
    seeds = table(test_id,role,entry_point,file);
    index = build_test_dependency_index(G,seeds,root);
    verifyEqual(testCase,index.status,["NOT_IN_GRAPH";"MISSING_ENTRY"]);
end
