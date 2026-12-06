function tests = test_design_traceability
    tests = functiontests(localfunctions);
end

function testImportDesign(testCase)
    filename = string(tempname) + ".json";
    cleanup = onCleanup(@() delete(filename)); %#ok<NASGU>
    raw = ['{"DOCUMENTS":[{"TITLE":"Test","NODES":[' ...
        '{"_NODE_TYPE":"REQUIREMENT","UID":"REQ-1","TITLE":"Requirement",' ...
        '"STATEMENT":"Example","STATUS":"Draft","CATEGORY":"Functional",' ...
        '"VERIFICATION":"Simulation"},' ...
        '{"_NODE_TYPE":"DESIGN_ELEMENT","UID":"DE-1","TITLE":"Model",' ...
        '"TYPE":"SimulinkModel","ARTIFACT":"model.slx",' ...
        '"RELATIONS":[{"TYPE":"Parent","VALUE":"REQ-1","ROLE":"AllocatedFrom"}]}]}]}'];
    fid = fopen(filename, 'w');
    assert(fid >= 0);
    fprintf(fid, '%s', raw);
    fclose(fid);
    db = import_requirements(filename);
    verifyEqual(testCase, db.design.design_id, "DE-1");
    verifyEqual(testCase, db.relations.target_id, "REQ-1");
    verifyEqual(testCase, height(db.requirements), 1);
end

function testResolveMissingArtifact(testCase)
    element = table("DE-1","SimulinkBlock","not_present.slx", ...
        'VariableNames',{'design_id','type','artifact'});
    [status, location] = resolve_design_element(element, tempname);
    verifyEqual(testCase, status, "MISSING_ARTIFACT");
    verifyEqual(testCase, location, "");
end

function testRejectInvalidArtifact(testCase)
    element = table("DE-1","SimulinkBlock","../outside.slx", ...
        'VariableNames',{'design_id','type','artifact'});
    [status, location] = resolve_design_element(element, tempname);
    verifyEqual(testCase, status, "ERROR");
    verifyEqual(testCase, location, "");
end
