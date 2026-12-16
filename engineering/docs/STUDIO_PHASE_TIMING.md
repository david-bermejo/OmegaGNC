# Campaign phase telemetry and dependency snapshot

Studio phase and test-plan messages remain unchanged. Version-1 sample
telemetry is unchanged. Normal MATLAB invocation has no extra Studio telemetry.

Dependency analysis is opt-in. Studio sends `ENGINEERING_STUDIO_DEPENDENCY_SNAPSHOT`
(on/off) with a control directory. Without an explicit request the default is
OFF. MATLAB clients can pass `struct('DependencySnapshot',true)` in campaign
options. Contradictory settings fail before execution. See
DEPENDENCY_PERFORMANCE.md for native graph inspection and planning.

No dependency refresh occurs on ordinary runs; `dependencies.mat` is omitted.
The archived metadata preserves `dependency_snapshot_requested` and observed
state (CAPTURED, SKIPPED, UNAVAILABLE) under the final manifest. Source hashes,
criteria, simulation settings and results are unchanged. Selective planning
requires a suitable historical full-refresh snapshot and a current refresh.

Phase timings are observed by Studio, not persisted as official evidence.
