function tests = test_studio_campaign_phase
    tests = functiontests(localfunctions);
end
function testOptionalTelemetry(testCase)
    old = getenv('ENGINEERING_STUDIO_CONTROL');
    cleanup = onCleanup(@() setenv('ENGINEERING_STUDIO_CONTROL',old)); %#ok<NASGU>
    setenv('ENGINEERING_STUDIO_CONTROL','');
    verifyEmpty(testCase,evalc("studio_campaign_phase('dependencies')"));
    setenv('ENGINEERING_STUDIO_CONTROL',tempdir);
    output = evalc("studio_campaign_phase('dependencies')");
    verifyEqual(testCase,strtrim(output),'STUDIO_PHASE:dependencies');
end
