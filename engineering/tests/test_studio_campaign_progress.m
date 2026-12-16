function tests = test_studio_campaign_progress
    tests = functiontests(localfunctions);
end

function testDisabledOutsideStudio(testCase)
    old = getenv('ENGINEERING_STUDIO_CONTROL');
    restore = onCleanup(@() setenv('ENGINEERING_STUDIO_CONTROL',old)); %#ok<NASGU>
    setenv('ENGINEERING_STUDIO_CONTROL','');
    text = evalc("studio_campaign_event('plan',struct('tests',2,'work',8)); studio_campaign_gate();");
    verifyEmpty(testCase,strtrim(text));
end

function testProtocolAndExpiredLease(testCase)
    old = getenv('ENGINEERING_STUDIO_CONTROL');
    folder = tempname; mkdir(folder);
    restore = onCleanup(@() cleanup(folder,old)); %#ok<NASGU>
    setenv('ENGINEERING_STUDIO_CONTROL',folder);
    text = strtrim(evalc("studio_campaign_event('plan',struct('tests',2,'work',8));"));
    verifyTrue(testCase,startsWith(text,'STUDIO_PROGRESS:'));
    event = jsondecode(extractAfter(string(text),'STUDIO_PROGRESS:'));
    verifyEqual(testCase,event.version,1);
    verifyEqual(testCase,event.kind,'plan');
    verifyEqual(testCase,event.work,8);
    fid = fopen(fullfile(folder,'pause.request'),'w');
    fprintf(fid,'0'); fclose(fid);
    text = evalc('studio_campaign_gate();');
    verifyEmpty(testCase,strtrim(text));
end

function cleanup(folder,old)
    setenv('ENGINEERING_STUDIO_CONTROL',old);
    rmdir(folder,'s');
end
