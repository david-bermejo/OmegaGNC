
function report = verify_attitude_control(metrics)

requirement = [
    "AOCS-PERF-001"
    "AOCS-PERF-002"
    "AOCS-PERF-003"
    "AOCS-PERF-004"
    ];

metric = [
    "Settling time"
    "Overshoot"
    "Steady-state error"
    "Peak torque"
    ];

value = [
    metrics.settling_time
    metrics.overshoot
    metrics.steady_state_error
    metrics.peak_torque
    ];

limit = [
    6
    5
    0.001
    15
    ];

unit = [
    "s"
    "%"
    "rad"
    "N*m"
    ];

passed = isfinite(value) & value <= limit;

status = repmat("FAIL", size(value));
status(passed) = "PASS";

report = table(requirement, metric, value, ...
    limit, unit, passed, status);

end
