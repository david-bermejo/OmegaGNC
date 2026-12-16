function tests=test_studio_campaign_profile
    tests=functiontests(localfunctions);
end
function testDefault(testCase)
    verifyEqual(testCase,studio_campaign_profile(),struct());
    verifyEqual(testCase,studio_campaign_profile("",2),struct());
    verifyEqual(testCase,studio_campaign_profile("project",8),struct());
end
function testExplicit(testCase)
    for mode=["normal","accelerator","rapid-accelerator"]
        p=studio_campaign_profile(mode,1);
        verifyEqual(testCase,p.SimulationMode,mode);
        verifyEqual(testCase,p.FastRestart,"off");
        if mode=="rapid-accelerator"
            verifyEqual(testCase,p.RapidAcceleratorUpToDateCheck,"on");
        else
            verifyFalse(testCase,isfield(p,'RapidAcceleratorUpToDateCheck'));
        end
    end
end
function testInvalid(testCase)
    verifyError(testCase,@() studio_campaign_profile("rapid-cached",1),'Engineering:Campaign:InvalidSimulationProfile');
    verifyError(testCase,@() studio_campaign_profile(["normal","accelerator"],1),'Engineering:Campaign:InvalidSimulationProfile');
    verifyError(testCase,@() studio_campaign_profile("rapid-accelerator",2),'Engineering:Campaign:UnsupportedSimulationProfile');
end
function testArchive(testCase)
    d=string(tempname);mkdir(d);cleanup=onCleanup(@() rmdir(d,'s')); %#ok<NASGU>
    studio_archive_profile(d,studio_campaign_profile());
    f=fullfile(d,'execution_profile.json');verifyFalse(testCase,isfile(f));
    studio_archive_profile(d,studio_campaign_profile("rapid-accelerator",1));
    m=jsondecode(fileread(f));verifyEqual(testCase,m.schema_version,1);
    verifyEqual(testCase,string(m.mode),"rapid-accelerator");verifyFalse(testCase,m.qualified);
    verifyEqual(testCase,string(m.rapid_up_to_date_check),"on");
end
