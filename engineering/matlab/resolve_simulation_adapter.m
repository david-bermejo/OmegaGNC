function name = resolve_simulation_adapter(test)
%RESOLVE_SIMULATION_ADAPTER Return the declared adapter or legacy default.
% The name is part of the normalized test specification, not session state.
    assert(istable(test) && height(test)==1, ...
        'Engineering:Simulation:InvalidTest','Expected exactly one test definition.');
    name = "configure_scenario_simulink";
    if ismember('adapter',test.Properties.VariableNames)
        name = string(test.adapter);
    end
    assert(isscalar(name) && ~ismissing(name) && strlength(name)>0 && ...
        all(cellfun(@isvarname,cellstr(split(name,'.')))), ...
        'Engineering:Simulation:InvalidAdapter','Invalid simulation adapter name.');
end
