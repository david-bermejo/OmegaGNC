function [metrics,units] = evaluate_simulation_output(test,simOut,cfg)
%EVALUATE_SIMULATION_OUTPUT Reject captured simulation errors before evaluation.
% Kept separate from sim() so the caller retains output if evaluation fails.
    assert(isa(simOut,'Simulink.SimulationOutput') && isscalar(simOut), ...
        'Engineering:Simulation:InvalidOutput','Expected one SimulationOutput.');
    message = simOut.ErrorMessage;
    assert(isempty(message) || all(strlength(string(message))==0,'all'), ...
        'Engineering:Simulation:ExecutionError','%s',message);
    [metrics,units] = feval(char(test.evaluator),simOut,cfg);
end
