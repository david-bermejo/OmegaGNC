# Explicit parallel Monte Carlo campaigns

Default: `run_verification_campaign()` executes in the parent session. To opt in:

```matlab
options = struct('MonteCarloWorkers',2);
[results,db,rvm,coverage,summary,runFolder] = ...
    run_verification_campaign("TC-CTL-003",options);
% Full campaign: run_verification_campaign([],options)
```

Only Monte Carlo samples within a test run concurrently. Deterministic tests
and test-case ordering are unchanged. Effective workers are limited to the
number of samples. There is no automatic retry or serial fallback. Failed or
missing worker chunks and failed launcher status prevent aggregation; the
verification test reports ERROR even if other samples succeeded. The existing
campaign manifest, RVM and report schemas remain compatible.

## Reproducibility

Both Monte Carlo paths and the benchmark call `execute_mc_sample`. The global
MATLAB RNG uses `mod(baseSeed + sampleID, 2^32)` with `twister`. Parameter
sampling remains unchanged (separate RandStream). This changes the old serial
MC global RNG policy from a continuous sequence to a per-sample seed. Historic
results remain immutable; compare stochastic campaigns against a new baseline.
MC uses Normal mode with Fast Restart off. Other modes remain benchmark-only.
The RNG policy does not reset random blocks with their own streams, external
state, persistent functions, callbacks, or project-specific initialization.
The project must be safe for isolated workers and resolve its inputs from the
project path. No custom initializer in formal campaigns yet.

## Evidence and resource limitations

Existing per-test MAT fields remain available. `monte_carlo` now also stores
sample IDs, per-sample elapsed times, RNG policy and execution metadata (backend,
worker count, profile, process status, errors, worker logs as raw bytes and
launcher report as raw bytes). `simOut` and `random_state` are retained by
workers and merged in global sample order. Only complete chunks are accepted;
if a worker dies before writing its result, its samples remain NOT_RUN.
Requested execution options are stored in the campaign and environment MAT.
Original MAT evidence is hashed by the existing manifest mechanism.

Working directories under `<artifacts>/verification/work` are not part of the
run manifest; they remain on disk for debugging and can be removed after the
campaign has completed and the evidence has been checked. Logs and results are
copied into archived MAT evidence. This version supports self-contained,
in-memory SimulationOutput data; file-backed logging, external files and
custom objects referring to scratch paths are not qualified. Do not remove
scratch for such configurations. Workers and the coordinator can each hold
multiple outputs in RAM; no chunked storage or memory quotas yet. Simultaneous
MATLAB sessions require suitable licensing. No timeout or cancellation yet.

## Acceptance check in MATLAB

Run `assertSuccess(runtests)` first. Then run the same MC test twice, once
with one worker and once with two, from the same saved source baseline:

```matlab
[a,~,~,~,~,serialFolder] = run_verification_campaign("TC-CTL-003");
[b,~,~,~,~,parallelFolder] = run_verification_campaign("TC-CTL-003", ...
    struct('MonteCarloWorkers',2));
x = load(fullfile(serialFolder,"tests/test_0001.mat"));
y = load(fullfile(parallelFolder,"tests/test_0001.mat"));
s = x.monte_carlo; p = y.monte_carlo;
assert(s.execution.process_ok && p.execution.process_ok);
assert(isequaln(s.configs,p.configs) && isequaln(s.draws,p.draws));
assert(isequaln(s.random_state,p.random_state));
[match,detail] = compare_mc_benchmark_metrics(s,p);
assert(match,'%s',detail);
assert(isequal(a.status,b.status) && all(ismember(b.status,["PASS","FAIL"])));
assert(all(cellfun(@(o)isa(o,'Simulink.SimulationOutput'),p.simOut)));
export_results_explorer(parallelFolder);
```

These are application-specific qualification checks, not a proof of signal
or distribution equivalence for arbitrary models. Revalidate each model and
profile, especially stochastic models and accelerated modes. A PASS criterion
is not formal tool qualification. MATLAB runtime tests must be executed locally.
