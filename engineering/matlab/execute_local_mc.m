function [result,wall] = execute_local_mc(test,configs,folder,workers,options)
%EXECUTE_LOCAL_MC Generic isolated local process backend (benchmark or evidence-retaining execution).
% The parent supplies already sampled configurations. The campaign coordinator owns formal evidence.
    if nargin<5, options=struct(); end
    assert(isstruct(options)&&isscalar(options)&&all(ismember(fieldnames(options), ...
        {'SimulationMode','FastRestart','Initializer','RetainEvidence'})), ...
        'Engineering:LocalMC:InvalidOptions','Unsupported local execution option.');
    if ~isfield(options,'SimulationMode'), options.SimulationMode="normal"; end
    if ~isfield(options,'FastRestart'), options.FastRestart="off"; end
    if ~isfield(options,'Initializer'), options.Initializer=""; end
    if ~isfield(options,'RetainEvidence'), options.RetainEvidence=false; end
    assert(islogical(options.RetainEvidence)&&isscalar(options.RetainEvidence), ...
        'Engineering:LocalMC:InvalidOptions','RetainEvidence must be scalar logical.');
    mode=string(options.SimulationMode); fr=string(options.FastRestart);
    init=string(options.Initializer);
    assert(isscalar(mode)&&ismember(mode,["normal","accelerator","rapid-accelerator"]) && ...
        isscalar(fr)&&ismember(fr,["off","on"]) && isscalar(init)&&~ismissing(init), ...
        'Engineering:LocalMC:InvalidOptions','Invalid local execution profile.');
    assert(iscell(configs)&&isvector(configs)&&~isempty(configs), ...
        'Engineering:LocalMC:InvalidInputs','Expected sampled configurations.');
    validateattributes(test.seed,{'numeric'},{'scalar','integer','>=',0,'<=',2^32-1,'finite'});
    partitions=local_mc_partitions(numel(configs),workers);
    assert_saved_configuration();
    config=engineering_project_config();
    root=string(config.root); folder=string(folder);
    assert(~isfolder(folder)&&~isfile(folder),'Engineering:LocalMC:ExistingFolder','Profile directory must be new.');
    % Restrict output to the configured artifact tree; canonicalize before mkdir.
    folder=canonical(folder);
    artifacts=canonical(config.artifacts);
    assert(under(folder,artifacts),'Engineering:LocalMC:InvalidFolder','Profile must be inside the artifact directory.');
    modelFile=string(which(char(test.model+".slx")));
    if strlength(modelFile)==0, modelFile=string(which(char(test.model+".mdl"))); end
    assert(strlength(modelFile)>0&&isfile(modelFile)&&under(modelFile,root), ...
        'Engineering:LocalMC:ModelNotFound','Expected a saved project-owned Simulink model.');
    % Capture the parent resolutions of the public adapter and evaluator.
    names=[resolve_simulation_adapter(test),string(test.evaluator), ...
        "execute_mc_sample","mc_sample_seed","prepare_simulation_input","evaluate_simulation_output"];
    if strlength(init)>0, names(end+1)=init; end
    locations=strings(size(names));
    for k=1:numel(names)
        assert(all(cellfun(@isvarname,cellstr(split(names(k),'.')))), ...
            'Engineering:LocalMC:InvalidFunction','Expected a named MATLAB function.');
        locations(k)=string(which(char(names(k))));
        assert(strlength(locations(k))>0&&isfile(locations(k))&&under(locations(k),root), ...
            'Engineering:LocalMC:MissingFunction','Expected a project-owned function: %s',names(k));
    end
    p=split(string(path),pathsep); keep=false(size(p));
    for k=1:numel(p)
        q=p(k);
        keep(k)=(same(q,root)||under(q,root)) && ~same(q,artifacts) && ~under(q,artifacts) && ...
            ~same(q,fullfile(root,'.venv')) && ~under(q,fullfile(root,'.venv')) && ...
            ~same(q,fullfile(root,'.git')) && ~under(q,fullfile(root,'.git'));
    end
    sourcePath=strjoin(p(keep),pathsep);
    assert(strlength(sourcePath)>0,'Engineering:LocalMC:MissingPath','No project source paths found.');
    python=config.python; executable=string(fullfile(matlabroot,'bin','matlab'));
    if ispc, executable=executable+".exe"; end
    launcher=fullfile(config.tools,'mc_local_processes.py');
    code=string(fileparts(mfilename('fullpath')));
    assert(isfile(python)&&isfile(executable)&&isfile(launcher),'Engineering:LocalMC:MissingTool','Missing executable or launcher.');
    % MATLAB system() uses a shell. Keep caller-selected paths literal.
    for value=[string(python),string(launcher),folder]
        if ispc, forbidden=[char(34),'%!']; else, forbidden=[char(34),'$`',char(92)]; end
        assert(~any(ismember(char(value),[forbidden,char(10),char(13)])), ...
            'Engineering:LocalMC:InvalidFolder','Unsupported shell characters in path.');
    end
    mkdir(folder); workerDirs=strings(workers,1);
    for w=1:workers
        workerDirs(w)=fullfile(folder,sprintf('worker_%02d',w)); mkdir(workerDirs(w));
        job=struct(); job.test=test; job.mode=mode; job.fast_restart=fr;
        job.model_file=modelFile; job.source_path=sourcePath; job.project_root=root;
        job.function_names=names; job.function_files=locations; job.initializer=init;
        job.retain_evidence=options.RetainEvidence;
        job.sample_ids=partitions{w}; job.configs=configs(job.sample_ids);
        save(fullfile(workerDirs(w),'job.mat'),'job','-v7.3');
    end
    request=struct(); request.matlab=executable; request.code=code;
    request.worker_dirs=cellstr(workerDirs); request.max_workers=workers;
    requestFile=fullfile(folder,'request.json'); outputFile=fullfile(folder,'processes.json');
    fid=fopen(requestFile,'w','n','UTF-8'); assert(fid>=0,'Cannot write request.');
    closeFile=onCleanup(@() fclose(fid)); fprintf(fid,'%s',jsonencode(request)); clear closeFile
    t=tic;
    [exitCode,message]=system(sprintf('"%s" "%s" "%s" "%s"',python,launcher,requestFile,outputFile));
    wall=toc(t); processOK=false;
    if isfile(outputFile)
        process=jsondecode(fileread(outputFile)); processOK=exitCode==0 && process.ok;
    end
    if exitCode~=0, fprintf(2,'Launcher status %d: %s\n',exitCode,message); end
    result=collect_local_mc_results(workerDirs,partitions,processOK,mode,fr,options.RetainEvidence,test.seed);
    result.worker_dirs=workerDirs;
    result.wall_seconds=wall;
end

function yes=under(p,root)
    p=replace(string(p),'\','/'); root=replace(string(root),'\','/');
    yes=startsWith(p,root+"/",IgnoreCase=ispc);
end
function yes=same(a,b)
    a=replace(string(a),'\','/'); b=replace(string(b),'\','/');
    if ispc, yes=strcmpi(a,b); else, yes=strcmp(a,b); end
end

function p=canonical(value)
    file=java.io.File(char(value));
    p=string(file.getCanonicalPath());
end
