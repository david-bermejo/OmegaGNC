function [metrics, units, mc] = run_monte_carlo(test, cfg, executionOptions)
%RUN_MONTE_CARLO Execute sampled configurations, retaining original outputs.
% Normal/off is the shared reference profile; acceleration remains experimental.
    if nargin<3, executionOptions=struct(); end
    executionOptions=normalize_campaign_execution(executionOptions);
    metrics=struct(); units=struct();
    count=test.sample_count;
    [configs,draws,parameters]=sample_monte_carlo(cfg,count,test.seed);
    mc=struct();
    mc.sample_count=count; mc.seed=test.seed; mc.sample_ids=(1:count)';
    mc.generator="mt19937ar / Inversion";
    mc.sample_rng_policy="twister / seed_plus_sample_id_mod_2^32 / v1";
    mc.parameters=parameters; mc.draws=draws; mc.configs=configs;
    mc.status=repmat("NOT_RUN",count,1); mc.error_details=strings(count,1);
    mc.simOut=cell(count,1); mc.metrics=cell(count,1); mc.units=cell(count,1);
    mc.random_state=cell(count,1); mc.samples=table(); mc.seconds=nan(count,1);
    workers=min(count,executionOptions.MonteCarloWorkers);
    profile=struct('SimulationMode',"normal",'FastRestart',"off");
    if isfield(executionOptions,'SimulationProfile')
        requested=studio_campaign_profile(executionOptions.SimulationProfile,executionOptions.MonteCarloWorkers);
        if ~isempty(fieldnames(requested)), profile=requested; end
    end
    mc.execution=struct('backend',"serial",'requested_workers',executionOptions.MonteCarloWorkers, ...
        'workers',workers,'profile',profile,'process_ok',true,'wall_seconds',NaN, ...
        'setup_error',"",'worker_errors',strings(0,1),'scratch_folder',"", ...
        'worker_logs',{{}},'launcher_report',uint8([]));
    saved_rng=rng; restore_rng=onCleanup(@() rng(saved_rng)); %#ok<NASGU>
    t=tic;
    if workers==1
        for i=1:count
            studio_campaign_gate();
            studioSampleTimer = tic;
            fprintf('Monte Carlo %s: sample %d/%d\n',test.test_id,i,count);
            sample=execute_mc_sample(test,configs{i},i,profile);
            mc.status(i)=sample.status; mc.error_details(i)=sample.error_details;
            mc.simOut{i}=sample.simOut; mc.metrics{i}=sample.metrics;
            mc.units{i}=sample.units; mc.random_state{i}=sample.random_state;
            mc.seconds(i)=sample.seconds;
            if sample.status=="ERROR", fprintf(2,'%s\n',sample.error_details); end
            studio_campaign_event('sample_end', struct('index',i,'seconds',toc(studioSampleTimer)));
        end
    else
        mc.execution.backend="local_processes";
        try
            projectConfig=engineering_project_config();
            base=fullfile(projectConfig.artifacts,'verification','work');
            if ~isfolder(base), mkdir(base); end
            scratch=string(tempname(base));
            mc.execution.scratch_folder=scratch;
            settings=profile; settings.RetainEvidence=true;
            result=execute_local_mc(test,configs,scratch,workers,settings);
            fields={'status','error_details','simOut','metrics','units','random_state','seconds'};
            for k=1:numel(fields), mc.(fields{k})=result.(fields{k}); end
            mc.execution.process_ok=result.process_ok;
            mc.execution.worker_errors=result.worker_errors;
        catch ME
            mc.execution.process_ok=false;
            mc.execution.setup_error=string(getReport(ME,'extended','hyperlinks','off'));
            mc.error_details(mc.status=="NOT_RUN")=mc.execution.setup_error;
        end
        % Copy diagnostics into the MAT evidence, not references to scratch files.
        % Leave scratch intact for troubleshooting; it is outside the manifest.
        if strlength(mc.execution.scratch_folder)>0
            scratch=mc.execution.scratch_folder;
            mc.execution.worker_logs=cell(workers,1);
            for w=1:workers
                file=fullfile(scratch,sprintf('worker_%02d',w),'worker.log');
                mc.execution.worker_logs{w}=read_log(file);
            end
            mc.execution.launcher_report=read_log(fullfile(scratch,'processes.json'));
        end
    end
    mc.execution.wall_seconds=toc(t);
    % Never aggregate partial results or trust a failed process as a PASS.
    if mc.execution.process_ok && all(mc.status=="OK")
        try
            [metrics,units,mc.samples]=aggregate_monte_carlo(mc.metrics,mc.units);
        catch ME
            mc.aggregation_error=string(getReport(ME,'extended','hyperlinks','off'));
        end
    end
end

function bytes=read_log(file)
    bytes=uint8([]);
    if ~isfile(file), return; end
    fid=fopen(file,'rb');
    if fid<0, return; end
    closeFile=onCleanup(@() fclose(fid)); %#ok<NASGU>
    bytes=fread(fid,Inf,'*uint8');
end
