# Engineering Framework — simulation profiles v1 (experimental)

Install into a known flat legacy, flat parallel, or vendored v0.1.0 framework, with or without the previously distributed progress hooks. The installer checks normalized source hashes for all affected files and refuses local variants instead of overwriting them. Commit or back up your project first. Close MATLAB and Studio during installation.

```powershell
$project = "C:\Users\dbermejos\Desktop\OmegaGNC"
& "$project\.venv\Scripts\python.exe" .\install_profiles.py --project $project
& "$project\.venv\Scripts\python.exe" .\install_profiles.py --project $project --apply
```

Only run the second command after a successful dry run. The backup is placed beside the project, not inside it. The installer also adds four MATLAB test functions and five Python test cases in the existing test directory. Reopen the MATLAB project so its dependency and path cache is refreshed. Run `assertSuccess(runtests)` and `python -m unittest discover -s tests -v` (use `engineering/tests` for a vendored framework).

## Execution contract

Studio passes `ENGINEERING_STUDIO_SIMULATION_PROFILE` to its own MATLAB child. `project` or empty preserves the previous behavior. The optional profile modes `normal`, `accelerator`, `rapid-accelerator` are explicit, serial-only, and require qualification on each model/project before formal use. They set `SimulationMode` and `FastRestart=off` on each SimulationInput, after the project adapter. Rapid explicitly sets `RapidAcceleratorUpToDateCheck=on`. A model may reject an unsupported mode; the existing error handling records ERROR, not a successful fallback. No persistent setting is written to the SLX by this extension.

For the newer campaign API, MATLAB callers may also pass `struct('MonteCarloWorkers',1,'SimulationProfile',"rapid-accelerator")` as the second argument. The legacy one-argument campaign signature is unchanged; Studio uses the subprocess environment. Existing standard calls and existing parallel Normal/off behavior are preserved. No unchecked cached mode, Fast Restart profile, generated-code storage policy, or process termination changes are included.

Explicit profiles archive their requested settings in `execution_profile.json`, included in the existing SHA-256 manifest, and in MAT evidence. This metadata is a request record, not proof of actual model equivalence or compiler reuse. They never update the standard latest report. The updated audit returns UNDETERMINED for these runs (even if artifact integrity passes), blocking ordinary re-verification reuse and reevaluation under the existing audit policy. Studio marks these runs as unqualified. Do not use the computed verdicts as formal acceptance evidence until model-specific qualification is defined and completed.

## Suggested qualification

Run a selected test first with Project default, then the same test using an explicit accelerated profile, comparing archived sample IDs, inputs, RNG policies, simulation outputs, metrics, units, and criterion decisions. Use model-specific absolute and relative tolerances. Repeat a representative MC case with changing structural parameters, cold and warm caches. Keep rebuild checks on until a validated policy can distinguish tunable from structural changes and verify target dependencies, build configuration, MATLAB version and compiler. Do not compare timing results across different sample counts, different logging, or incomplete executions. The extension does not perform that numerical qualification automatically.
