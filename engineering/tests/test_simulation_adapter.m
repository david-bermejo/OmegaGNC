function tests = test_simulation_adapter
    tests = functiontests(localfunctions);
end

function testDefaultName(testCase)
    t = table("Example",'VariableNames',{'model'});
    verifyEqual(testCase,resolve_simulation_adapter(t),"configure_scenario_simulink");
end

function testInvalidName(testCase)
    t = definition("Example");
    t.adapter = "invalid()";
    verifyError(testCase,@() resolve_simulation_adapter(t),'Engineering:Simulation:InvalidAdapter');
end

function testUnknownAdapter(testCase)
    t = definition("Example");
    t.adapter = "engineering_fixture_missing_adapter_9825";
    verifyError(testCase,@() prepare_simulation_input(t,struct()),'Engineering:Simulation:AdapterNotFound');
end

function testImportAdapter(testCase)
    filename = string(tempname)+".json";
    cleanup = onCleanup(@() delete(filename)); %#ok<NASGU>
    req = struct('x_NODE_TYPE','REQUIREMENT','UID','R1','TITLE','Test', ...
        'STATEMENT','Test requirement','STATUS','Draft','CATEGORY','Performance','VERIFICATION','Simulation');
    criterion = struct('x_NODE_TYPE','CRITERION','UID','C1','METRIC','amplitude', ...
        'OPERATOR','==','LIMIT','3','UNIT','1', ...
        'RELATIONS',struct('TYPE','Parent','VALUE','R1','ROLE','Verifies'));
    t = struct('x_NODE_TYPE','TEST_CASE','UID','T1','TITLE','Test', ...
        'PURPOSE','Verification','MODEL','Example','SCENARIO','fixture_adapter_scenario', ...
        'EVALUATOR','fixture_adapter_evaluate', ...
        'RELATIONS',struct('TYPE','Parent','VALUE','C1','ROLE','Evaluates'));
    custom = t; custom.UID = 'T2'; custom.ADAPTER = 'fixture_adapter_configure';
    write_fixture(filename,{req,criterion,t,custom});
    db = import_requirements(filename);
    verifyEqual(testCase,db.tests.adapter,["configure_scenario_simulink";"fixture_adapter_configure"]);
    custom.ADAPTER = 'bad()';
    write_fixture(filename,{req,criterion,t,custom});
    verifyError(testCase,@() import_requirements(filename),'Engineering:Simulation:InvalidAdapter');
end

function testLegacyConfiguration(testCase)
    [model,cleanup] = create_model(); %#ok<ASGLU>
    set_param(model+"/Source",'Value','scenario.amplitude');
    t = definition(model); t.adapter = "configure_scenario_simulink";
    cfg = struct('amplitude',4,'simulation',struct('stop_time',0.2));
    % Compare against the exact former construction in the campaign runner.
    old = Simulink.SimulationInput(model);
    old = setVariable(old,"scenario",cfg,Workspace=model);
    old = setModelParameter(old,StopTime=string(cfg.simulation.stop_time));
    new = prepare_simulation_input(t,cfg);
    a = sim(old); b = sim(new);
    verifyEqual(testCase,a.adapter_signal,b.adapter_signal);
    verifyEqual(testCase,b.adapter_signal(end),4);
    verifyEqual(testCase,string(get_param(model+"/Source",'Value')),"scenario.amplitude");
end

function testRejectInvalidAdapterOutput(testCase)
    [model,cleanup] = create_model(); %#ok<ASGLU>
    t = definition(model);
    cfg = fixture_adapter_scenario(); cfg.invalid_output = true;
    verifyError(testCase,@() prepare_simulation_input(t,cfg),'Engineering:Simulation:InvalidInput');
end

function testRejectDifferentModel(testCase)
    [model,cleanup] = create_model(); %#ok<ASGLU>
    [other,otherCleanup] = create_model(); %#ok<ASGLU>
    t = definition(model); cfg = fixture_adapter_scenario(); cfg.other_model = other;
    verifyError(testCase,@() prepare_simulation_input(t,cfg),'Engineering:Simulation:ModelMismatch');
end

function testRejectUnsupportedOptions(testCase)
    t = definition("Example");
    verifyError(testCase,@() prepare_simulation_input(t,struct(),struct('Unknown',true)), ...
        'Engineering:Simulation:InvalidOptions');
end

function testCustomDeterministicRun(testCase)
    [model,cleanup] = create_model(); %#ok<ASGLU>
    t = definition(model);
    db.tests = t;
    db.criteria = table("C1","amplitude","==",3,"1", ...
        'VariableNames',{'criterion_id','metric','operator','limit','unit'});
    db.relations = table("T1","C1","Evaluates", ...
        'VariableNames',{'source_id','target_id','role'});
    report = run_test_case(db,"T1");
    verifyEqual(testCase,report.status,"PASS");
    verifyEqual(testCase,report.value,3);
    verifyEqual(testCase,string(get_param(model+"/Source",'Value')),"1");
end

function testCustomMonteCarloRun(testCase)
    [model,cleanup] = create_model(); %#ok<ASGLU>
    t = definition(model); t.sample_count = 3; t.seed = 42;
    cfg = fixture_adapter_scenario();
    cfg.monte_carlo = struct('path',"amplitude",'distribution',"Uniform",'a',2,'b',4);
    previous=rng;
    [metrics,units,mc] = run_monte_carlo(t,cfg);
    verifyEqual(testCase,rng,previous);
    verifyEqual(testCase,mc.sample_ids,(1:3)');
    verifyEqual(testCase,cellfun(@(x)double(x.Seed),mc.random_state),[43;44;45]);
    verifyTrue(testCase,mc.execution.process_ok);
    verifyEqual(testCase,mc.execution.backend,"serial");
    verifyTrue(testCase,all(cellfun(@(x)isa(x,'Simulink.SimulationOutput'),mc.simOut)));
    assertTrue(testCase,all(mc.status=="OK"),strjoin(mc.error_details,newline));
    verifyEqual(testCase,mc.samples.amplitude,mc.draws(:,1),'AbsTol',1e-12);
    verifyEqual(testCase,metrics.amplitude_max,max(mc.draws(:,1)),'AbsTol',1e-12);
    verifyEqual(testCase,units.amplitude_max,"1");
    verifyEqual(testCase,string(get_param(model+"/Source",'Value')),"1");
end

function testRejectCapturedError(testCase)
    [model,cleanup] = create_model(); %#ok<ASGLU>
    t = definition(model); cfg = fixture_adapter_scenario();
    in = prepare_simulation_input(t,cfg);
    in = setBlockParameter(in,model+"/Source",'Value','engineering_undefined_fixture_9825');
    in = setModelParameter(in,CaptureErrors="on");
    out = sim(in);
    verifyError(testCase,@() evaluate_simulation_output(t,out,cfg),'Engineering:Simulation:ExecutionError');
end

function t = definition(model)
    t = table("T1","Adapter test","Verification",model,"fixture_adapter_scenario", ...
        "fixture_adapter_evaluate",1,NaN,"fixture_adapter_configure", ...
        'VariableNames',{'test_id','title','purpose','model','scenario','evaluator','sample_count','seed','adapter'});
end

function [model,cleanup] = create_model()
    [~,name] = fileparts(tempname);
    model = string(matlab.lang.makeValidName(['adapter_' char(name)]));
    new_system(model);
    cleanup = onCleanup(@() close_system(model,0));
    add_block('simulink/Sources/Constant',model+"/Source",'Value','1');
    add_block('simulink/Sinks/To Workspace',model+"/Sink", ...
        'VariableName','adapter_signal','SaveFormat','Array');
    add_line(model,'Source/1','Sink/1');
    set_param(model,'SolverType','Fixed-step','Solver','FixedStepDiscrete', ...
        'FixedStep','0.1','StopTime','0.2','ReturnWorkspaceOutputs','on');
end

function write_fixture(filename,nodes)
    raw = struct('DOCUMENTS',struct('TITLE','Test','NODES',{nodes}));
    text = strrep(jsonencode(raw),'"x_NODE_TYPE"','"_NODE_TYPE"');
    fid = fopen(filename,'w'); assert(fid>=0);
    cleanup = onCleanup(@() fclose(fid)); %#ok<NASGU>
    fwrite(fid,text,'char');
end
