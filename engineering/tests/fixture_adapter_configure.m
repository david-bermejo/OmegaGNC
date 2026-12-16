function in = fixture_adapter_configure(test,cfg)
% Synthetic project convention: configure a block, not a scenario variable.
    if isfield(cfg,'invalid_output') && cfg.invalid_output
        in = 1;
        return
    end
    model = test.model;
    if isfield(cfg,'other_model'), model = cfg.other_model; end
    in = Simulink.SimulationInput(model);
    in = setBlockParameter(in,model+"/Source",'Value',num2str(cfg.amplitude,17));
    in = setModelParameter(in,StopTime=string(cfg.duration));
end
