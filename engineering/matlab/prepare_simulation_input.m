function in = prepare_simulation_input(test,cfg,options)
%PREPARE_SIMULATION_INPUT Common Simulink configuration contract, version 1.
% The declared adapter must return one SimulationInput for the test model.
% Execution options belong to the caller, not to the domain adapter.
    if nargin<3, options=struct(); end
    adapter = resolve_simulation_adapter(test);
    assert(isstruct(options) && isscalar(options) && ...
        all(ismember(fieldnames(options),{'SimulationMode','FastRestart','RapidAcceleratorUpToDateCheck'})), ...
        'Engineering:Simulation:InvalidOptions','Unsupported execution options.');
    assert(strlength(string(which(char(adapter))))>0, ...
        'Engineering:Simulation:AdapterNotFound','Simulation adapter not found: %s',adapter);
    % Explicit reference keeps the legacy adapter visible to static analysis.
    if adapter=="configure_scenario_simulink"
        in = configure_scenario_simulink(test,cfg);
    else
        in = feval(char(adapter),test,cfg);
    end
    assert(isa(in,'Simulink.SimulationInput') && isscalar(in), ...
        'Engineering:Simulation:InvalidInput','Adapter must return one SimulationInput.');
    assert(string(in.ModelName)==string(test.model), ...
        'Engineering:Simulation:ModelMismatch','Adapter returned a different model.');
    if isfield(options,'SimulationMode')
        mode = string(options.SimulationMode);
        assert(isscalar(mode) && ismember(mode,["normal","accelerator","rapid-accelerator"]), ...
            'Engineering:Simulation:InvalidOptions','Invalid SimulationMode.');
        in = setModelParameter(in,SimulationMode=mode);
    end
    if isfield(options,'FastRestart')
        restart = string(options.FastRestart);
        assert(isscalar(restart) && ismember(restart,["on","off"]), ...
            'Engineering:Simulation:InvalidOptions','Invalid FastRestart.');
        in = setModelParameter(in,FastRestart=restart);
    end
    if isfield(options,'RapidAcceleratorUpToDateCheck')
        check=string(options.RapidAcceleratorUpToDateCheck);
        assert(isscalar(check)&&check=="on"&&isfield(options,'SimulationMode')&& ...
            string(options.SimulationMode)=="rapid-accelerator"&&isfield(options,'FastRestart')&& ...
            string(options.FastRestart)=="off", ...
            'Engineering:Simulation:InvalidOptions','Rapid profile requires rebuild check on and Fast Restart off.');
        in=setModelParameter(in,RapidAcceleratorUpToDateCheck=check);
    end
end
