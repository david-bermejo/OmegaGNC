function tests=test_campaign_execution
    tests=functiontests(localfunctions);
end

function testDefault(testCase)
    verifyEqual(testCase,normalize_campaign_execution(),struct('MonteCarloWorkers',1));
end
function testExplicitWorkers(testCase)
    verifyEqual(testCase,normalize_campaign_execution(struct('MonteCarloWorkers',uint32(2))), ...
        struct('MonteCarloWorkers',2));
end
function testInvalidOptions(testCase)
    for value={0,-1,1.5,NaN,Inf,true,"2",[1 2]}
        verifyError(testCase,@() normalize_campaign_execution(struct('MonteCarloWorkers',value{1})), ...
            'Engineering:Campaign:InvalidOptions');
    end
    verifyError(testCase,@() normalize_campaign_execution(struct('FastRestart',true)), ...
        'Engineering:Campaign:InvalidOptions');
end
function testDependencySnapshotOptions(testCase)
    opts=normalize_campaign_execution(struct('DependencySnapshot',true));
    verifyTrue(testCase,opts.DependencySnapshot);
    verifyEqual(testCase,opts.MonteCarloWorkers,1);
    for value={1,"on",[true false]}
        verifyError(testCase,@() normalize_campaign_execution(struct('DependencySnapshot',value{1})), ...
            'Engineering:Campaign:InvalidOptions');
    end
end

function testDependencySnapshotPolicy(testCase)
    oldControl=getenv('ENGINEERING_STUDIO_CONTROL');
    oldSetting=getenv('ENGINEERING_STUDIO_DEPENDENCY_SNAPSHOT');
    restore=onCleanup(@() restore_dependency_environment(oldControl,oldSetting)); %#ok<NASGU>
    setenv('ENGINEERING_STUDIO_CONTROL','');
    setenv('ENGINEERING_STUDIO_DEPENDENCY_SNAPSHOT','on');
    verifyFalse(testCase,campaign_dependency_snapshot_requested());
    verifyTrue(testCase,campaign_dependency_snapshot_requested(struct('DependencySnapshot',true)));
    setenv('ENGINEERING_STUDIO_CONTROL',tempdir);
    verifyTrue(testCase,campaign_dependency_snapshot_requested());
    verifyError(testCase,@() campaign_dependency_snapshot_requested(struct('DependencySnapshot',false)), ...
        'Engineering:Campaign:InvalidOptions');
    setenv('ENGINEERING_STUDIO_DEPENDENCY_SNAPSHOT','off');
    verifyFalse(testCase,campaign_dependency_snapshot_requested());
    setenv('ENGINEERING_STUDIO_DEPENDENCY_SNAPSHOT','');
    verifyFalse(testCase,campaign_dependency_snapshot_requested());
    setenv('ENGINEERING_STUDIO_DEPENDENCY_SNAPSHOT','unknown');
    verifyError(testCase,@() campaign_dependency_snapshot_requested(), ...
        'Engineering:Campaign:InvalidOptions');
end

function restore_dependency_environment(control,setting)
    setenv('ENGINEERING_STUDIO_CONTROL',control);
    setenv('ENGINEERING_STUDIO_DEPENDENCY_SNAPSHOT',setting);
end

function testSeedWrap(testCase)
    verifyEqual(testCase,mc_sample_seed(42,1),43);
    verifyEqual(testCase,mc_sample_seed(2^32-1,1),0);
    verifyEqual(testCase,mc_sample_seed(2^32-1,2),1);
end
function testSampleFailureAndRNGRestoration(testCase)
    test=table("Example",42,"not_a_valid_adapter()",'VariableNames',{'model','seed','adapter'});
    previous=rng;
    out=execute_mc_sample(test,struct(),2,struct());
    verifyEqual(testCase,out.status,"ERROR");
    verifyEqual(testCase,double(out.random_state.Seed),44);
    verifyEqual(testCase,rng,previous);
    verifyNotEmpty(testCase,out.error_details);
end
function testRetainedEvidence(testCase)
    [dirs,p,cleanup]=fixture(); %#ok<ASGLU>
    out=collect_local_mc_results(dirs,p,true,"normal","off",true,42);
    verifyTrue(testCase,out.process_ok);
    verifyEqual(testCase,out.status,["ERROR";"ERROR";"ERROR"]);
    verifyEqual(testCase,cellfun(@(s)double(s.Seed),out.random_state),[43;44;45]);
    verifyEqual(testCase,out.simOut,cell(3,1));
end
function testMissingRNGRejected(testCase)
    [dirs,p,cleanup]=fixture(); %#ok<ASGLU>
    file=fullfile(dirs(2),'result.mat'); data=load(file); result=data.result;
    result=rmfield(result,'random_state'); save(file,'result');
    out=collect_local_mc_results(dirs,p,true,"normal","off",true,42);
    verifyFalse(testCase,out.process_ok);
    verifyEqual(testCase,out.status,["ERROR";"NOT_RUN";"NOT_RUN"]);
end
function testWrongRNGRejected(testCase)
    [dirs,p,cleanup]=fixture(); %#ok<ASGLU>
    file=fullfile(dirs(2),'result.mat'); data=load(file); result=data.result;
    result.random_state{1}.Seed=17; save(file,'result');
    out=collect_local_mc_results(dirs,p,true,"normal","off",true,42);
    verifyFalse(testCase,out.process_ok);
    verifyTrue(testCase,all(out.status(p{2})=="NOT_RUN"));
end
function testSuccessfulSampleRequiresOutput(testCase)
    [dirs,p,cleanup]=fixture(); %#ok<ASGLU>
    file=fullfile(dirs(1),'result.mat'); data=load(file); result=data.result;
    result.status(1)="OK"; save(file,'result');
    out=collect_local_mc_results(dirs,p,true,"normal","off",true,42);
    verifyFalse(testCase,out.process_ok);
    verifyEqual(testCase,out.status(1),"NOT_RUN");
end
function testFailedProcessCannotBeSuccessful(testCase)
    [dirs,p,cleanup]=fixture(); %#ok<ASGLU>
    out=collect_local_mc_results(dirs,p,false,"normal","off",true,42);
    verifyFalse(testCase,out.process_ok);
    verifyEqual(testCase,out.status,repmat("ERROR",3,1));
end

function [dirs,p,cleanup]=fixture()
    root=string(tempname); mkdir(root);
    cleanup=onCleanup(@() rmdir(root,'s'));
    saved=rng; restore=onCleanup(@() rng(saved)); %#ok<NASGU>
    p=local_mc_partitions(3,2); dirs=strings(2,1);
    for w=1:2
        dirs(w)=fullfile(root,"worker_"+w); mkdir(dirs(w));
        ids=p{w}; n=numel(ids);
        result=struct(); result.sample_ids=ids;
        result.status=repmat("ERROR",n,1); result.error_details=repmat("Fixture error",n,1);
        result.metrics=cell(n,1); result.units=cell(n,1); result.seconds=ones(n,1);
        result.matlab_version=string(version); result.mode="normal"; result.fast_restart="off";
        result.simOut=cell(n,1); result.random_state=cell(n,1);
        for j=1:n
            rng(mc_sample_seed(42,ids(j)),'twister'); result.random_state{j}=rng;
        end
        save(fullfile(dirs(w),'result.mat'),'result');
    end
end
