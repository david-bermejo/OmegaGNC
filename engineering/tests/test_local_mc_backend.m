function tests = test_local_mc_backend
    tests = functiontests(localfunctions);
end

function testUnevenPartitions(testCase)
    p=local_mc_partitions(13,4);
    verifyEqual(testCase,vertcat(p{:}),(1:13)');
    verifyEqual(testCase,cellfun(@numel,p),[3;3;3;4]);
end
function testSingleWorker(testCase)
    p=local_mc_partitions(3,1);
    verifyEqual(testCase,p,{(1:3)'});
end
function testOrderedMerge(testCase)
    [dirs,p,cleanup]=fixture(); %#ok<ASGLU>
    out=collect_local_mc_results(dirs,p,true,"normal","off");
    verifyTrue(testCase,out.process_ok);
    verifyEqual(testCase,out.status,repmat("OK",5,1));
    verifyEqual(testCase,cellfun(@(m)m.x,out.metrics),(1:5)');
end
function testMissingChunk(testCase)
    [dirs,p,cleanup]=fixture(); %#ok<ASGLU>
    delete(fullfile(dirs(2),'result.mat'));
    out=collect_local_mc_results(dirs,p,false,"normal","off");
    verifyFalse(testCase,out.process_ok);
    verifyEqual(testCase,out.status,["OK";"OK";"NOT_RUN";"NOT_RUN";"NOT_RUN"]);
end
function testWrongSampleIdentity(testCase)
    [dirs,p,cleanup]=fixture(); %#ok<ASGLU>
    file=fullfile(dirs(2),'result.mat'); data=load(file); result=data.result;
    result.sample_ids=flipud(result.sample_ids); save(file,'result');
    out=collect_local_mc_results(dirs,p,true,"normal","off");
    verifyFalse(testCase,out.process_ok);
    verifyTrue(testCase,all(out.status(p{2})=="NOT_RUN"));
end
function testWrongProfile(testCase)
    [dirs,p,cleanup]=fixture(); %#ok<ASGLU>
    out=collect_local_mc_results(dirs,p,true,"accelerator","on");
    verifyFalse(testCase,out.process_ok);
    verifyTrue(testCase,all(out.status=="NOT_RUN"));
end
function testFailedSampleRetained(testCase)
    [dirs,p,cleanup]=fixture(); %#ok<ASGLU>
    file=fullfile(dirs(1),'result.mat'); data=load(file); result=data.result;
    result.status(1)="ERROR"; result.error_details(1)="Evaluator failed"; save(file,'result');
    out=collect_local_mc_results(dirs,p,true,"normal","off");
    verifyTrue(testCase,out.process_ok); % process completion != successful samples
    verifyEqual(testCase,out.status(1),"ERROR");
    verifyEqual(testCase,out.error_details(1),"Evaluator failed");
    verifyFalse(testCase,compare_mc_benchmark_metrics(out,out));
end
function [dirs,p,cleanup]=fixture()
    root=string(tempname); mkdir(root);
    cleanup=onCleanup(@() rmdir(root,'s'));
    p=local_mc_partitions(5,2); dirs=strings(2,1);
    for w=1:2
        dirs(w)=fullfile(root,"worker_"+w); mkdir(dirs(w));
        ids=p{w}; n=numel(ids);
        result=struct(); result.sample_ids=ids;
        result.status=repmat("OK",n,1); result.error_details=strings(n,1);
        result.metrics=arrayfun(@(i)struct('x',i),ids,'UniformOutput',false);
        result.units=repmat({struct('x',"1")},n,1); result.seconds=ones(n,1);
        result.matlab_version=string(version); result.mode="normal"; result.fast_restart="off";
        save(fullfile(dirs(w),'result.mat'),'result');
    end
end
