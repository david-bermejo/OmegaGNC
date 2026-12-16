# Generic local Monte Carlo backend — qualification

Run in the existing MATLAB Project:

```matlab
[report, folder, profiles] = benchmark_monte_carlo("TC-CTL-003",12,2);
```

This now tests Normal mode with one fresh MATLAB process and with two
independent processes. To also compare Fast Restart, Accelerator and Rapid
Accelerator profiles, explicitly opt in:

```matlab
opts = struct('TryAccelerated',true);
[report, folder, profiles] = benchmark_monte_carlo("TC-CTL-003",12,2,opts);
```

If enabled, the fastest matching serial profile is repeated in parallel.
All profiles share exactly the same precomputed configurations. No model,
evaluator, adapter or dispersion names are hardcoded. If the test ID is omitted,
there must be exactly one Monte Carlo test in the specification. Otherwise pass
its ID explicitly. Each profile is independently initialized and failures are
reported without substituting a different mode. Fast Restart is opt-in because
not all parameters are tunable; target checks are not suppressed. If the normal
reference fails, no parallel profile can be qualified.

## Reusable backend

`execute_local_mc(test,configs,folder,workers,options)` accepts a normalized
one-row test definition, precomputed sample configurations, a fresh directory
inside the configured artifacts tree, and a worker count. Options are
`SimulationMode`, `FastRestart` and `Initializer`. The launcher bounds concurrent
processes, passes `-singleCompThread`, and assigns every process its own working
directory, Simulink cache and code generation folder. This limits numerical
threads, not all compiler/Simulink threads or RAM. The coordinator is synchronous.
Sample IDs are partitioned deterministically and merged in original order;
missing, malformed or wrong-version chunks cannot qualify. Per-worker logs and
process status are retained. The time measured includes MATLAB launch, compile,
simulation, evaluation and worker result storage, but not preparation of job MAT
files or final merge.

The worker inherits project-owned source paths, not the current workspace or
project startup hooks. Saved SLX/MDL models and project-owned adapter/evaluator
functions are required; the worker checks their resolved source paths. If external
libraries or initialization are needed, provide an explicit, trusted, project-owned
function via `opts.Initializer = "initialize_worker"`. Its signature is
`initialize_worker(projectRoot)`. It runs once per child before model loading;
it must not write project sources, redirect caches or use shared writable state.
The worker restores its working directory and cache configuration afterwards.
This is process isolation, not a sandbox: trusted code, callbacks, external I/O,
licenses and concurrent safety are the project's responsibility. Do not edit
source files during a benchmark. No automatic timeout, cancellation or memory
quota is implemented.

The global MATLAB RNG is reset per sample using test seed + sample ID modulo
2^32; this matches across worker counts, but differs from the original serial
campaign RNG stream. Other random streams, persistent state and stochastic
blocks may not be equivalent. This backend is not yet a replacement for the
formal campaign runner: it retains metrics, units, sample status and logs but
not full simulation outputs. No verification evidence is created. The existing
serial campaign runner is unchanged.

Inspect `benchmark.csv`, `benchmark.mat`, `inputs.mat`, each `processes.json`,
`worker.log` and `result.mat`. Metrics comparison uses 1e-9 absolute plus 1e-8
relative tolerance and logical events must match exactly. Acceptance verdicts
must match and be PASS or FAIL; a matching FAIL does not mean the requirement
passed. Matching metric values does not establish signal equivalence. Speedups
are reported only for matching profiles. Test both independent and correlated
cases before integrating this backend into formal campaigns.

Multiple local MATLAB sessions require appropriate MATLAB/Simulink license
entitlements. Confirm the applicable terms with your license administrator;
no PCT or additional Python package is used by this launcher. Begin with two
workers because startup/compilation may outweigh any speedup for small models.

## Tests

`runtests("engineering/tests/test_local_mc_backend.m")` exercises partitioning and chunk
validation. Python tests exercise real mock subprocesses, missing outputs,
failed workers and concurrency caps. The benchmark above is the actual MATLAB
multiprocess integration test.
