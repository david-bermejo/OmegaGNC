function [metrics, units] = assess_attitude_control(simOut, cfg)

% Extract logged signals
logs = simOut.logsout;

state = logs.getElement("state").Values;
command = logs.getElement("command").Values;
reference = logs.getElement("reference").Values;

t = state.angle.Time(:);
theta = state.angle.Data(:);

tu = command.torque.Time(:);
torque = command.torque.Data(:);

% Reference step
initial = cfg.reference.initial;
target = cfg.reference.final;
amplitude = target - initial;

assert(abs(amplitude) > eps, ...
    "A nonzero reference step is required.");

% Actual command application time
idx = find(abs(reference.Data(:) - initial) ...
    > abs(amplitude)*1e-6, 1, "first");

assert(~isempty(idx), "Reference step not detected.");

t_step = reference.Time(idx);

% Evaluate response after the reference step
mask = t >= t_step;
tr = t(mask) - t_step;
response = theta(mask);

assert(~isempty(response), "No response samples.");

% Normalized response
normalized = (response - initial) / amplitude;

% Settling time (2% criterion)
tolerance = 0.02 * abs(amplitude);

outside = find(abs(response - target) > tolerance);

if isempty(outside)
    metrics.settling_time = tr(1);
elseif outside(end) == numel(tr)
    metrics.settling_time = NaN;
else
    metrics.settling_time = tr(outside(end) + 1);
end

% Overshoot [%]
metrics.overshoot = ...
    max(0, max(normalized) - 1) * 100;

% Final pointing error [rad]
metrics.steady_state_error = ...
    abs(response(end) - target);

% Maximum absolute torque [N*m]
metrics.peak_torque = max(abs(torque));

% Control effort (zero-order held torque)
metrics.control_effort = ...
    sum(torque(1:end-1).^2 .* diff(tu));

% Metric units
units.settling_time      = "s";
units.overshoot          = "%";
units.steady_state_error = "rad";
units.peak_torque        = "N*m";
units.control_effort     = "N^2*m^2*s";

end
