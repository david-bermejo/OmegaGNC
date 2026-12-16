function mc_benchmark_worker()
%MC_BENCHMARK_WORKER Generic noninteractive qualification worker.
% Separate cache, code generation, working directory and MATLAB process.
    folder = string(getenv('ENGINEERING_MC_JOB'));
    assert(strlength(folder)>0 && isfile(fullfile(folder,'job.mat')), ...
        'Missing benchmark job.');
    data = load(fullfile(folder,'job.mat'),'job');
    job = data.job;
    cd(folder);
    % Only inherit source paths, not the parent session's generated folders.
    addpath(char(job.source_path));
    Simulink.fileGenControl('set', 'CacheFolder',char(fullfile(folder,'cache')), ...
        'CodeGenFolder',char(fullfile(folder,'code')), 'createDir',true);
    % An optional trusted project function initializes external dependencies
    % or workspace data. It must not write project sources or shared outputs.
    if strlength(job.initializer)>0
        assert_resolutions(job);
        feval(char(job.initializer),job.project_root);
        cd(folder);
        Simulink.fileGenControl('set','CacheFolder',char(fullfile(folder,'cache')), ...
            'CodeGenFolder',char(fullfile(folder,'code')),'createDir',true);
    end
    assert_resolutions(job);
    model = char(job.test.model);
    [~,~,ext]=fileparts(job.model_file);
    assert(same_path(string(which(char(string(model)+ext))),job.model_file), ...
        'Engineering:LocalMC:ModelMismatch','Worker resolves a different model.');
    load_system(char(job.model_file));
    assert(same_path(string(get_param(model,'FileName')),job.model_file), ...
        'Engineering:LocalMC:ModelMismatch','Loaded model differs from expected source.');
    cleanup = onCleanup(@() release_model(model)); %#ok<NASGU>
    n = numel(job.sample_ids);
    result.sample_ids = job.sample_ids(:);
    result.status = repmat("NOT_RUN",n,1);
    result.error_details = strings(n,1);
    result.metrics = cell(n,1);
    result.units = cell(n,1);
    result.seconds = nan(n,1);
    result.matlab_version = string(version);
    result.mode = job.mode;
    result.fast_restart = job.fast_restart;
    retain = isfield(job,'retain_evidence') && job.retain_evidence;
    if retain
        result.simOut=cell(n,1);
        result.random_state=cell(n,1);
    end
    options=struct('SimulationMode',job.mode,'FastRestart',job.fast_restart);
    for i = 1:n
        sample=execute_mc_sample(job.test,job.configs{i},job.sample_ids(i),options);
        result.status(i)=sample.status;
        result.error_details(i)=sample.error_details;
        result.metrics{i}=sample.metrics;
        result.units{i}=sample.units;
        result.seconds(i)=sample.seconds;
        if retain
            result.simOut{i}=sample.simOut;
            result.random_state{i}=sample.random_state;
        end
        if sample.status=="ERROR", fprintf(2,'%s\n',sample.error_details); end
        fprintf('Sample %d: %s (%.3f s)\n',job.sample_ids(i),sample.status,sample.seconds);
        clear sample
    end
    % Terminate Fast Restart before reporting completion. No source save.
    clear cleanup
    save(fullfile(folder,'result.tmp.mat'),'result','-v7.3');
    [ok,message]=movefile(fullfile(folder,'result.tmp.mat'),fullfile(folder,'result.mat'));
    assert(ok,'Engineering:LocalMC:SaveFailed','%s',message);
end

function release_model(model)
    if bdIsLoaded(model)
        if strcmp(get_param(model,'FastRestart'),'on')
            set_param(model,'FastRestart','off');
        end
        close_system(model,0);
    end
end

function assert_resolutions(job)
    for k=1:numel(job.function_names)
        assert(same_path(string(which(char(job.function_names(k)))),job.function_files(k)), ...
            'Engineering:LocalMC:FunctionMismatch','Worker resolves a different function: %s',job.function_names(k));
    end
end
function yes=same_path(a,b)
    a=replace(string(a),'\','/'); b=replace(string(b),'\','/');
    if ispc, yes=strcmpi(a,b); else, yes=strcmp(a,b); end
end
