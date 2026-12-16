# Incremental dependency analysis

Requires the consolidated framework with cancellation (Studio 0.6.5).
This patch also includes the Phase Timing Patch (Studio 0.7.2).
No Studio changes or additional dependencies are required. No simulation or
acceptance algorithm changes are made. Dependency indexes remain advisory.

## Configure the native persistent cache (MATLAB R2026b)

Close the project. In `matlab.toml`, add the following table (or update the
existing table, do not duplicate it):

```toml
[project.dependency-analyzer]
cache-file = "generated/dependencycache.graphml"
```

Create `generated` before reopening the project. It is ignored by the existing
OmegaGNC `.gitignore`; verify with `git check-ignore generated/dependencycache.graphml`.
Do not commit the cache or share it across unrelated projects/releases. The
first native analysis may still be a full analysis. MATLAB owns cache
invalidation, including analysis option changes. The framework does not reuse
archived indexes as current dependencies. If source discovery or environment
changes produce suspicious results, run a full scan and compare before using
impact planning; the static graph cannot prove a test unaffected.

The `matlab.toml` edit is intentionally manual so local path settings are
preserved. For projects with another artifacts location, choose an equivalent
ignored cache path. Legacy XML projects can set Dependency Cache File in
MATLAB Project settings instead.

## Measurement

With no concurrent project edits or analyses, run:

```matlab
assertSuccess(runtests('test_test_dependencies.m'));
report = benchmark_dependency_analysis();
```

The benchmark exports requirements once, forces a full scan, then performs two
incremental scans, and asserts equality of the complete per-role indexes.
It reports native scan, seed resolution and indexing separately. It does not
include StrictDoc export time or MATLAB startup. For a cross-session check,
close/reopen MATLAB (do not delete the cache) and run `assess_test_dependencies()`
again. Inspect `currentProject().DependencyCacheFile` and whether the file exists.
Also compare after editing a tracked model/configuration in a disposable worktree.
For a deliberate refresh: `assess_test_dependencies([], "full")`.

The campaign snapshot includes `dependencyAnalysis` in `dependencies.mat`,
recording the requested mode (not a claim of cache hit), timings, graph size,
and actual BFS count. The previous index and seed fields are unchanged. Studio's
existing phase telemetry and logs show the time spent on the dependency phase.

## Complexity

A traversal is performed once per distinct resolved entry node rather than
once per seed; file existence checks for graph nodes only cover the reachable
union. Final index materialization remains proportional to the number of
(test, role, artifact) relationships, as required by the existing evidence schema.
The analyzer itself is still native MATLAB. Full scanning of project files may
remain costly. Inspect the size of the native graph/project file list if warm
scans remain slow, in particular whether environments or generated outputs
are being scanned. Do not remove real model dependencies to improve timing.

MathWorks API references:
- https://www.mathworks.com/help/matlab/ref/matlab.project.project.updatedependencies.html
- https://www.mathworks.com/help/matlab/ref/matlab.toml.html
- https://www.mathworks.com/help/simulink/ug/project-ci-jenkins.html

For synthetic scaling independent of the native analyzer, run
`benchmark_dependency_index()`. It checks exact row and traversal counts for
100, 500 and 1000 tests sharing four entry points in a 64-node graph. The last
case materializes 250,000 per-role rows while doing only four BFS traversals.
This is not a benchmark of Simulink or a real industrial project.
