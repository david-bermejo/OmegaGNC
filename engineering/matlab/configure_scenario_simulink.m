function in = configure_scenario_simulink(test,cfg)
%CONFIGURE_SCENARIO_SIMULINK Compatibility adapter for existing projects.
% Only this adapter assumes the scenario Model Workspace variable and
% cfg.simulation.stop_time. Other projects may declare their own adapter.
    in = Simulink.SimulationInput(test.model);
    in = setVariable(in,"scenario",cfg,Workspace=test.model);
    in = setModelParameter(in,StopTime=string(cfg.simulation.stop_time));
end
