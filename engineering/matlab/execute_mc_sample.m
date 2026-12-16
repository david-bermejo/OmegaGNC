function sample = execute_mc_sample(test,cfg,id,options)
%EXECUTE_MC_SAMPLE One sample with identical global RNG policy in both backends.
% Model-specific random sources, persistent state and callbacks are not reset here.
    saved=rng;
    restore=onCleanup(@() rng(saved)); %#ok<NASGU>
    rng(mc_sample_seed(test.seed,id),'twister');
    sample=struct('status',"ERROR",'error_details',"",'metrics',[], ...
        'units',[],'simOut',[],'random_state',rng,'seconds',NaN);
    t=tic;
    try
        in=prepare_simulation_input(test,cfg,options);
        sample.simOut=sim(in);
        [sample.metrics,sample.units]=evaluate_simulation_output(test,sample.simOut,cfg);
        sample.status="OK";
    catch ME
        sample.error_details=string(getReport(ME,'extended','hyperlinks','off'));
    end
    sample.seconds=toc(t);
end
