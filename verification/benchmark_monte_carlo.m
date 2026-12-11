function [report, folder, profiles] = benchmark_monte_carlo(testID, count, workers)
%BENCHMARK_MONTE_CARLO Isolated performance pilot, not verification evidence.
% Compare serial simulation modes and local independent MATLAB processes.
% Current deterministic OmegaGNC plant/evaluators only. No PCT required.
    if nargin<1, testID="TC-CTL-003"; end
    if nargin<2, count=12; end
    if nargin<3, workers=2; end
    validateattributes(count,{'numeric'},{'scalar','integer','>=',2,'finite'});
    validateattributes(workers,{'numeric'},{'scalar','integer','>=',2,'<=',count,'finite'});
    assert_saved_configuration();
    project=currentProject;
    root=string(project.RootFolder);
    config=engineering_project_config(root);
    base=fullfile(config.artifacts,'benchmarks');
    if ~isfolder(base), mkdir(base); end
    folder=string(tempname(base)); mkdir(folder);
    fprintf('Benchmark directory: %s\n',folder);
    export_requirements(fullfile(folder,'strictdoc_export'),config);
    files=dir(fullfile(folder,'strictdoc_export','**','index.json'));
    assert(numel(files)==1,'Expected one StrictDoc export.');
    db=import_requirements(fullfile(files(1).folder,files(1).name));
    test=db.tests(db.tests.test_id==string(testID),:);
    assert(height(test)==1 && test.sample_count>1,'Expected a Monte Carlo test.');
    assert(ismember(test.evaluator,["assess_attitude_control","assess_attitude_control_probability"]), ...
        'Pilot limited to the current deterministic GNC evaluators.');
    assert(test.model=="GNC_Simulator",'Pilot limited to GNC_Simulator.');
    assert(resolve_simulation_adapter(test)=="configure_scenario_simulink", ...
        'Pilot limited to the existing scenario configuration convention.');
    modelFile=string(which(char(test.model+".slx")));
    assert(strlength(modelFile)>0,'Model not found.');
    saved=rng; restore=onCleanup(@() rng(saved)); %#ok<NASGU>
    rng(test.seed,'twister');
    cfg=feval(char(test.scenario));
    [configs,draws,parameters]=sample_monte_carlo(cfg,count,test.seed);
    % Do not change sample rate or other structural parameters in Fast Restart.
    % Both supplied scenarios disperse only physical values/initial conditions.
    assert(all(ismember(parameters,["spacecraft.J","initial.theta","initial.omega"])), ...
        'Pilot supports physical and initial-condition dispersions only.');
    p=split(string(path),pathsep);
    q=replace(p,"\","/"); r=replace(root,"\","/");
    keep=startsWith(q,r+"/",IgnoreCase=ispc)|strcmpi(q,r);
    keep=keep & ~contains(q,["/.venv/","/generated/","/.git/"],IgnoreCase=ispc) ...
        & ~endsWith(q,["/.venv","/generated","/.git"],IgnoreCase=ispc);
    a=replace(string(config.artifacts),"\","/");
    keep=keep & ~startsWith(q,a+"/",IgnoreCase=ispc) & ~strcmpi(q,a);
    sourcePath=strjoin(p(keep),pathsep);
    assert(strlength(sourcePath)>0,'No project source paths found.');
    python=config.python;
    executable=fullfile(matlabroot,'bin','matlab.exe');
    if ~ispc
        executable=fullfile(matlabroot,'bin','matlab');
    end
    launcher=fullfile(config.tools,'mc_local_processes.py');
    assert(isfile(python)&&isfile(executable)&&isfile(launcher),'Missing launcher or executable.');
    code=string(fileparts(mfilename('fullpath')));
    links=db.relations(db.relations.source_id==test.test_id & db.relations.role=="Evaluates",:);
    criteria=db.criteria(ismember(db.criteria.criterion_id,links.target_id),:);
    save(fullfile(folder,'inputs.mat'),'test','configs','draws','parameters','criteria','-v7');

    names=["Normal","Normal_FR","Accelerator_FR","Rapid_FR"];
    modes=["normal","normal","accelerator","rapid-accelerator"];
    restarts=["off","on","on","on"];
    profiles=cell(5,1);
    rows=cell(5,1);
    for k=1:4
        [profiles{k},rows{k}]=execute(names(k),modes(k),restarts(k),1);
        if k==1
            baseline=profiles{k};
        end
        rows{k}=check(rows{k},profiles{k},baseline);
    end
    valid=find(cellfun(@(x) x.metrics_match && x.verdict_match,rows(1:4)));
    if ~isempty(valid)
        times=cellfun(@(x) x.wall_seconds,rows(valid));
        [~,best]=min(times); best=valid(best);
        [profiles{5},rows{5}]=execute("Local_"+workers+"_"+names(best), ...
            modes(best),restarts(best),workers);
        rows{5}=check(rows{5},profiles{5},baseline);
        rows{5}.same_mode_speedup=rows{best}.wall_seconds/rows{5}.wall_seconds;
    else
        rows{5}=make_row("Local_parallel",workers,NaN,0,NaN);
        rows{5}.detail="Skipped: no valid serial reference";
    end
    report=struct2table(vertcat(rows{:}));
    report.speedup_vs_normal=report.wall_seconds(1)./report.wall_seconds;
    writetable(report,fullfile(folder,'benchmark.csv'));
    save(fullfile(folder,'benchmark.mat'),'report','profiles','-v7');
    disp(report);

    function [result,row]=execute(name,mode,fr,nworkers)
        fprintf('\nBenchmark %s (%d processes)\n',name,nworkers);
        profileFolder=fullfile(folder,name); mkdir(profileFolder);
        workerDirs=strings(nworkers,1);
        edges=floor((0:nworkers)*count/nworkers);
        for w=1:nworkers
            workerDirs(w)=fullfile(profileFolder,sprintf('worker_%02d',w));
            mkdir(workerDirs(w));
            job=struct(); job.test=test; job.mode=mode; job.fast_restart=fr;
            job.model_file=modelFile; job.source_path=sourcePath;
            job.sample_ids=(edges(w)+1:edges(w+1))';
            job.configs=configs(job.sample_ids);
            save(fullfile(workerDirs(w),'job.mat'),'job','-v7');
        end
        request=struct(); request.matlab=executable; request.code=code;
        request.worker_dirs=cellstr(workerDirs);
        requestFile=fullfile(profileFolder,'request.json');
        outputFile=fullfile(profileFolder,'processes.json');
        fid=fopen(requestFile,'w','n','UTF-8'); assert(fid>=0,'Cannot write request.');
        fprintf(fid,'%s',jsonencode(request)); fclose(fid);
        t=tic;
        [exitCode,message]=system(sprintf('"%s" "%s" "%s" "%s"', ...
            python,launcher,requestFile,outputFile));
        wall=toc(t);
        result.sample_ids=(1:count)'; result.status=repmat("NOT_RUN",count,1);
        result.error_details=strings(count,1); result.metrics=cell(count,1);
        result.units=cell(count,1); result.seconds=nan(count,1);
        result.process_ok=false;
        if isfile(outputFile)
            process=jsondecode(fileread(outputFile));
            result.process_ok=exitCode==0 && process.ok;
        end
        if exitCode~=0, fprintf(2,'Launcher status %d: %s\n',exitCode,message); end
        for w=1:nworkers
            file=fullfile(workerDirs(w),'result.mat');
            if ~isfile(file), continue; end
            data=load(file,'result'); d=data.result;
            ids=(edges(w)+1:edges(w+1))';
            if ~isequal(d.sample_ids,ids) || d.matlab_version~=string(version)
                result.process_ok=false; continue
            end
            result.status(ids)=d.status; result.error_details(ids)=d.error_details;
            result.metrics(ids)=d.metrics; result.units(ids)=d.units;
            result.seconds(ids)=d.seconds;
        end
        finite=result.seconds(isfinite(result.seconds));
        workSeconds=sum(finite);
        row=make_row(name,nworkers,wall,nnz(result.status=="OK"),workSeconds);
    end

    function row=check(row,result,reference)
        if ~(result.process_ok&&reference.process_ok)
            row.detail="Worker process failed; inspect worker.log"; return
        end
        [row.metrics_match,row.detail]=compare_mc_benchmark_metrics(reference,result);
        if ~row.metrics_match, return; end
        try
            [m,u]=aggregate_monte_carlo(result.metrics,result.units);
            [a,b]=aggregate_monte_carlo(reference.metrics,reference.units);
            v=verify_metrics(m,u,criteria); ref=verify_metrics(a,b,criteria);
            row.verdict_match=isequal(v.status,ref.status);
            if ~row.verdict_match, row.detail="Acceptance verdict changed"; end
        catch ME
            row.detail="Aggregation/verification error: "+string(ME.message);
        end
    end
end

function row=make_row(name,workers,wall,ok,workSeconds)
    row=struct('profile',name,'processes',workers,'wall_seconds',wall, ...
        'successful_samples',ok,'sum_sample_seconds',workSeconds, ...
        'metrics_match',false,'verdict_match',false,'same_mode_speedup',NaN,'detail',"");
end
