function mc_benchmark_worker()
%MC_BENCHMARK_WORKER Noninteractive worker; invoked only by the benchmark.
% Separate cache, code generation, working directory and MATLAB process.
    folder = string(getenv('OMEGAGNC_MC_JOB'));
    assert(strlength(folder)>0 && isfile(fullfile(folder,'job.mat')), ...
        'Missing benchmark job.');
    data = load(fullfile(folder,'job.mat'),'job');
    job = data.job;
    cd(folder);
    % Only inherit source paths, not the parent session's generated folders.
    addpath(char(job.source_path));
    Simulink.fileGenControl('set', 'CacheFolder',char(fullfile(folder,'cache')), ...
        'CodeGenFolder',char(fullfile(folder,'code')), 'createDir',true);
    model = char(job.test.model);
    assert(strcmpi(string(which(char(string(model) + ".slx"))),job.model_file), ...
        'Worker resolves a different model.');
    load_system(model);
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
    for i = 1:n
        t = tic;
        try
            % Benchmark uses deterministic plant/evaluator. Explicit per-ID
            % RNG makes the pilot independent of worker assignment.
            rng(mod(double(job.test.seed)+double(job.sample_ids(i)),2^32),'twister');
            cfg = job.configs{i};
            in = Simulink.SimulationInput(model);
            in = setVariable(in,'scenario',cfg,Workspace=string(model));
            in = setModelParameter(in,StopTime=string(cfg.simulation.stop_time), ...
                SimulationMode=job.mode,FastRestart=job.fast_restart);
            out = sim(in);
            assert(strlength(string(out.ErrorMessage))==0, '%s',out.ErrorMessage);
            [result.metrics{i},result.units{i}] = feval(char(job.test.evaluator),out,cfg);
            result.status(i) = "OK";
            clear out
        catch ME
            result.status(i) = "ERROR";
            result.error_details(i) = string(getReport(ME,'extended','hyperlinks','off'));
            fprintf(2,'%s\n',result.error_details(i));
        end
        result.seconds(i) = toc(t);
        fprintf('Sample %d: %s (%.3f s)\n',job.sample_ids(i),result.status(i),result.seconds(i));
    end
    % Terminate Fast Restart before reporting completion. No source save.
    clear cleanup
    save(fullfile(folder,'result.mat'),'result','-v7');
end

function release_model(model)
    if bdIsLoaded(model)
        if strcmp(get_param(model,'FastRestart'),'on')
            set_param(model,'FastRestart','off');
        end
        close_system(model,0);
    end
end
