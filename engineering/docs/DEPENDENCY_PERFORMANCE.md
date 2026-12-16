# Native dependency analysis, outside the ordinary campaign path

MATLAB owns the technical graph and its persistent GraphML cache. No second
cache, graph serializer, fingerprint system, external analyzer or toolbox is
required. The test/role index is a projection of `currentProject.Dependencies`
using native `bfsearch`. It is rebuilt from the declared model, scenario,
evaluator and adapter seeds, not stored as a reusable current graph.

## Run and inspect independently

```matlab
run_verification_campaign("TC-CTL-001"); % no dependency refresh (default)
[index,G,db,seeds,analysis] = assess_test_dependencies([], "existing");
[index,G,db,seeds,analysis] = assess_test_dependencies([], "full");
```

`existing` (also the default for `assess_test_dependencies`) reads the native
graph without updating it; `analysis.freshness` is UNKNOWN. A missing or
incomplete graph is not silently refreshed. `incremental` explicitly calls
MATLAB's incremental analyzer. `full` requests a fresh native analysis with
model parameters enabled. REFRESHED means a refresh was requested and returned
successfully, not that static analysis proves all dynamic dependencies.

The native graph remains unchanged, including generated artifacts. The index
classifies dependencies under the configured artifacts directory as Generated.
Only existing `.slxc` non-entry nodes are classified DERIVED_CACHE and ignored
for source-impact comparison. Other generated and missing dependencies retain
conservative treatment. The framework does not edit the models or graph.

## Establish a historical dependency snapshot when needed

```matlab
[~,~,~,~,~,runFolder] = run_verification_campaign([], ...
    struct('DependencySnapshot',true));
[plan,details] = plan_reverification(runFolder);
```

The explicit snapshot refreshes the native graph before simulations and records
its index and analysis metadata under the existing evidence manifest. Ordinary
runs omit the snapshot, but retain Git/source hashes, specification, results,
criteria, reports and manifests. A skipped snapshot means no selective
reverification baseline; it does not change verification criteria or verdicts.
A standalone analysis is advisory, not a way to attach new evidence to old runs.

Planning refreshes dependencies only if a suitable historical snapshot exists.
It checks historical integrity, tool/environment identity and source stability
using the existing audit, including a recheck after refresh. Without a usable
snapshot it recommends all tests without invoking the analyzer. Legacy snapshots
without the new full-refresh metadata (including the abandoned custom cache)
are conservatively ineligible. A REVIEW recommendation never authorizes reuse.
Do not edit source files, paths or model parameters while analyzing or running.

## Native cache setup (optional, MATLAB R2026b)

Keep the existing `[project.dependency-analyzer]` table in `matlab.toml`, with
`cache-file = "generated/dependencycache.graphml"` (or an equivalent ignored
path). This is managed by MATLAB. No change to the user's TOML is needed.

## Measurement

`benchmark_dependency_analysis()` performs one explicit full scan and two
reads of the existing graph using the same requirements export, reports native
refresh, graph read, seed and index timings, and checks index equality.
`assess_test_dependencies([], "existing")` avoids any requested refresh.
`benchmark_dependency_index()` is the unchanged synthetic scale benchmark.

References: https://www.mathworks.com/help/matlab/ref/matlab.project.project.updatedependencies.html
and https://www.mathworks.com/help/matlab/ref/digraph.bfsearch.html

The explicit opt-in snapshot is available in Studio 0.7.3. A dedicated native
analysis/baseline workspace is a future UI increment, not part of this patch.
