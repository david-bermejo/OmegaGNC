function [report, folder, profiles] = benchmark_monte_carlo(testID, count, workers, options)
%BENCHMARK_MONTE_CARLO Qualify local execution on any compatible project test.
% Normal mode is always the reference; acceleration is an explicit opt-in.
% This is not a formal verification campaign.
    if nargin<1, testID=""; end
    if nargin<2, count=12; end
    if nargin<3, workers=2; end
    if nargin<4, options=struct(); end
    validateattributes(count,{'numeric'},{'scalar','integer','>=',2,'finite'});
    validateattributes(workers,{'numeric'},{'scalar','integer','>=',2,'<=',count,'finite'});
    assert(isstruct(options)&&isscalar(options)&&all(ismember(fieldnames(options), ...
        {'TryAccelerated','Initializer'})), ...
        'Engineering:LocalMC:InvalidOptions','Unsupported benchmark option.');
    if ~isfield(options,'TryAccelerated'), options.TryAccelerated=false; end
    if ~isfield(options,'Initializer'), options.Initializer=""; end
    assert(islogical(options.TryAccelerated)&&isscalar(options.TryAccelerated), ...
        'Engineering:LocalMC:InvalidOptions','TryAccelerated must be a scalar logical.');
    assert_saved_configuration();
    config=engineering_project_config();
    base=fullfile(config.artifacts,'benchmarks');
    if ~isfolder(base), mkdir(base); end
    folder=string(tempname(base)); mkdir(folder);
    fprintf('Benchmark directory: %s\n',folder);
    export_requirements(fullfile(folder,'strictdoc_export'),config);
    files=dir(fullfile(folder,'strictdoc_export','**','index.json'));
    assert(numel(files)==1,'Expected one StrictDoc export.');
    db=import_requirements(fullfile(files(1).folder,files(1).name));
    if strlength(string(testID))==0
        candidates=db.tests(db.tests.sample_count>1,:);
        assert(height(candidates)==1,'Engineering:LocalMC:SelectTest','Specify a Monte Carlo test ID explicitly.');
        testID=candidates.test_id;
    end
    test=db.tests(db.tests.test_id==string(testID),:);
    assert(height(test)==1 && test.sample_count>1,'Expected a Monte Carlo test.');
    saved=rng; restore=onCleanup(@() rng(saved)); %#ok<NASGU>
    rng(test.seed,'twister');
    cfg=feval(char(test.scenario));
    [configs,draws,parameters]=sample_monte_carlo(cfg,count,test.seed);
    links=db.relations(db.relations.source_id==test.test_id & db.relations.role=="Evaluates",:);
    criteria=db.criteria(ismember(db.criteria.criterion_id,links.target_id),:);
    assert(~isempty(criteria)&&height(criteria)==height(links),'Expected valid acceptance criteria.');
    save(fullfile(folder,'inputs.mat'),'test','configs','draws','parameters','criteria','options','-v7.3');

    names="Normal"; modes="normal"; restarts="off";
    if options.TryAccelerated
        names=[names,"Normal_FR","Accelerator_FR","Rapid_FR"];
        modes=[modes,"normal","accelerator","rapid-accelerator"];
        restarts=[restarts,"on","on","on"];
    end
    nProfiles=numel(names);
    profiles=cell(nProfiles+1,1); rows=cell(nProfiles+1,1);
    for k=1:nProfiles
        [profiles{k},rows{k}]=execute(names(k),modes(k),restarts(k),1);
        rows{k}=check(rows{k},profiles{k},profiles{1});
    end
    valid=find(cellfun(@(x) x.metrics_match && x.verdict_match,rows(1:nProfiles)));
    if ~isempty(valid)
        times=cellfun(@(x) x.wall_seconds,rows(valid));
        [~,best]=min(times); best=valid(best);
        [profiles{end},rows{end}]=execute("Local_"+workers+"_"+names(best), ...
            modes(best),restarts(best),workers);
        rows{end}=check(rows{end},profiles{end},profiles{1});
        if rows{end}.metrics_match && rows{end}.verdict_match
            rows{end}.same_mode_speedup=rows{best}.wall_seconds/rows{end}.wall_seconds;
        end
    else
        rows{end}=make_row("Local_parallel",workers,NaN,0,NaN);
        rows{end}.detail="Skipped: no valid serial reference";
    end
    report=struct2table(vertcat(rows{:}));
    report.speedup_vs_normal=nan(height(report),1);
    matching=report.metrics_match & report.verdict_match;
    report.speedup_vs_normal(matching)=report.wall_seconds(1)./report.wall_seconds(matching);
    writetable(report,fullfile(folder,'benchmark.csv'));
    save(fullfile(folder,'benchmark.mat'),'report','profiles','-v7.3');
    disp(report);

    function [result,row]=execute(name,mode,fr,nworkers)
        fprintf('\nBenchmark %s (%d processes)\n',name,nworkers);
        settings=struct('SimulationMode',mode,'FastRestart',fr,'Initializer',options.Initializer);
        try
            [result,wall]=execute_local_mc(test,configs,fullfile(folder,name),nworkers,settings);
            workSeconds=sum(result.seconds(isfinite(result.seconds)));
            row=make_row(name,nworkers,wall,nnz(result.status=="OK"),workSeconds);
        catch ME
            % A profile setup failure is explicit; never substitute another mode.
            result=struct('process_ok',false,'setup_error',string(getReport(ME,'extended','hyperlinks','off')));
            row=make_row(name,nworkers,NaN,0,NaN);
            row.detail="Profile setup failed: "+string(ME.message);
            fprintf(2,'%s\n',result.setup_error);
        end
    end

    function row=check(row,result,reference)
        if ~(result.process_ok&&reference.process_ok)
            if strlength(row.detail)==0
                row.detail="Worker process or reference failed; inspect worker.log and profiles";
            end
            return
        end
        try
            [row.metrics_match,row.detail]=compare_mc_benchmark_metrics(reference,result);
            if ~row.metrics_match, return; end
            [m,u]=aggregate_monte_carlo(result.metrics,result.units);
            [a,b]=aggregate_monte_carlo(reference.metrics,reference.units);
            v=verify_metrics(m,u,criteria); ref=verify_metrics(a,b,criteria);
            row.verdict_match=isequal(v.status,ref.status) && ...
                all(ismember(v.status,["PASS","FAIL"]));
            if ~row.verdict_match, row.detail="Invalid or changed acceptance verdict"; end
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
