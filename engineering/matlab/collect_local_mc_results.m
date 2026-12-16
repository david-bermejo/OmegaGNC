function result = collect_local_mc_results(workerDirs,partitions,processOK,mode,fr,retain,seed)
%COLLECT_LOCAL_MC_RESULTS Preserve global sample order; reject malformed chunks.
    if nargin<6, retain=false; end
    if nargin<7, seed=NaN; end
    count = sum(cellfun(@numel,partitions));
    result.sample_ids = (1:count)';
    result.status = repmat("NOT_RUN",count,1);
    result.error_details = strings(count,1);
    result.metrics = cell(count,1);
    result.units = cell(count,1);
    result.seconds = nan(count,1);
    result.process_ok = logical(processOK);
    result.worker_errors = strings(numel(partitions),1);
    if retain
        result.simOut=cell(count,1);
        result.random_state=cell(count,1);
    end
    for w=1:numel(partitions)
        ids = partitions{w};
        try
            data = load(fullfile(workerDirs(w),'result.mat'),'result');
            d = data.result;
            n = numel(ids);
            assert(isequal(d.sample_ids,ids) && isequal(d.matlab_version,string(version)) && ...
                isequal(d.mode,mode) && isequal(d.fast_restart,fr), ...
                'Engineering:LocalMC:InvalidResult','Worker identity, profile or MATLAB version mismatch.');
            assert(isstring(d.status) && isequal(size(d.status),[n,1]) && ...
                all(ismember(d.status,["OK","ERROR"])) && ...
                isstring(d.error_details) && isequal(size(d.error_details),[n,1]) && ...
                iscell(d.metrics) && isequal(size(d.metrics),[n,1]) && ...
                iscell(d.units) && isequal(size(d.units),[n,1]) && ...
                isnumeric(d.seconds) && isreal(d.seconds) && isequal(size(d.seconds),[n,1]) && ...
                all(isfinite(d.seconds) & d.seconds>=0), ...
                'Engineering:LocalMC:InvalidResult','Malformed worker result.');
            if retain
                assert(iscell(d.simOut)&&isequal(size(d.simOut),[n,1]) && ...
                    iscell(d.random_state)&&isequal(size(d.random_state),[n,1]), ...
                    'Engineering:LocalMC:InvalidResult','Missing sample evidence.');
                for j=1:n
                    state=d.random_state{j};
                    assert(isstruct(state)&&isscalar(state)&&isfield(state,'Type') && ...
                        isfield(state,'Seed')&&isfield(state,'State') && ...
                        strcmp(state.Type,'twister')&&isnumeric(state.Seed)&&isscalar(state.Seed) && ...
                        double(state.Seed)==mc_sample_seed(seed,ids(j)) && ...
                        ~isempty(state.State), ...
                        'Engineering:LocalMC:InvalidResult','Invalid sample RNG evidence.');
                    assert(d.status(j)~="OK" || isa(d.simOut{j},'Simulink.SimulationOutput'), ...
                        'Engineering:LocalMC:InvalidResult','Successful sample lacks SimulationOutput.');
                end
                result.simOut(ids)=d.simOut;
                result.random_state(ids)=d.random_state;
            end
            result.status(ids)=d.status;
            result.error_details(ids)=d.error_details;
            result.metrics(ids)=d.metrics;
            result.units(ids)=d.units;
            result.seconds(ids)=d.seconds;
        catch ME
            result.process_ok=false;
            result.worker_errors(w)=string(ME.message);
            result.error_details(ids)=repmat("Worker "+w+": "+string(ME.message),numel(ids),1);
        end
    end
end
