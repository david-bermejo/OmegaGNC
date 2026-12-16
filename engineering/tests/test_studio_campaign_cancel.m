function tests = test_studio_campaign_cancel
    tests = functiontests(localfunctions);
end

function testOptInAndExactMarker(testCase)
    folder = tempname; mkdir(folder);
    old = testCase.TestData.environment;
    restore = onCleanup(@() cleanup(folder,old)); %#ok<NASGU>
    setenv('ENGINEERING_STUDIO_CONTROL',folder);
    setenv('ENGINEERING_STUDIO_CANCEL_V1','');
    write_marker(folder,'cancel-v1');
    verifyFalse(testCase,studio_campaign_cancel_requested());
    studio_campaign_gate();
    setenv('ENGINEERING_STUDIO_CANCEL_V1','1');
    verifyTrue(testCase,studio_campaign_cancel_requested());
    verifyError(testCase,@studio_campaign_gate,'Engineering:Campaign:Cancelled');
    write_marker(folder,'invalid');
    verifyFalse(testCase,studio_campaign_cancel_requested());
    studio_campaign_gate();
end

function testCancellationTakesPrecedenceOverPause(testCase)
    folder = tempname; mkdir(folder);
    old = testCase.TestData.environment;
    restore = onCleanup(@() cleanup(folder,old)); %#ok<NASGU>
    setenv('ENGINEERING_STUDIO_CONTROL',folder);
    setenv('ENGINEERING_STUDIO_CANCEL_V1','1');
    fid = fopen(fullfile(folder,'pause.request'),'w');
    fprintf(fid,'%.3f',posixtime(datetime('now','TimeZone','UTC'))); fclose(fid);
    write_marker(folder,'cancel-v1');
    verifyError(testCase,@studio_campaign_gate,'Engineering:Campaign:Cancelled');
end

function setup(testCase)
    testCase.TestData.environment = {getenv('ENGINEERING_STUDIO_CONTROL'),getenv('ENGINEERING_STUDIO_CANCEL_V1')};
end

function write_marker(folder,text)
    fid = fopen(fullfile(folder,'cancel.request'),'w');
    fprintf(fid,'%s',text); fclose(fid);
end

function cleanup(folder,values)
    setenv('ENGINEERING_STUDIO_CONTROL',values{1});
    setenv('ENGINEERING_STUDIO_CANCEL_V1',values{2});
    rmdir(folder,'s');
end
