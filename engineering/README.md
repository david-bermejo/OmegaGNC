# Engineering Framework 0.1.0

Generic MATLAB/Simulink verification and engineering infrastructure. OmegaGNC
is a consumer, not part of this package. This is the first vendorable release,
not yet a fully independent, qualified simulation platform.

## Install in another project

1. Copy the complete `engineering/` directory into the repository root as
   ordinary files. Commit it with the consuming project. Do not ignore it or
   install it as an external search-path directory or a Git submodule yet:
   provenance currently hashes individual Git-visible project files.
2. Add `engineering/matlab` to `[folders].path` and `engineering/tests` to
   `[folders].test` in the project's `matlab.toml`. Keep model, scenario,
   custom adapter and evaluator paths in the project's own path entries.
3. Create `engineering.toml` (schema version 1; see docs/PROJECT_CONFIGURATION.md).
   Keep artifacts excluded from Git. Use a project-local `.venv` or set the
   absolute `ENGINEERING_PYTHON` environment variable. Python >= 3.11 is
   required for TOML; the supplied lockfile is copied from the tested reference
   project's dependency list, not newly resolved or validated on this host.
4. Provide a StrictDoc specification conforming to the requirement importer
   and a saved model, scenario function, optional adapter and evaluator.
   The default adapter uses the `scenario` model-workspace convention; custom
   adapters may configure other inputs. See docs/SIMULATION_ADAPTER.md.

Run `engineering_project_config()`, `assertSuccess(runtests)` and
`export_requirements()` from MATLAB. Python tests can be run with
`python -m unittest discover -s engineering/tests -p "test_*.py"`.

Public function names and evidence formats are unchanged. The package version
is stored in `VERSION` and returned as `cfg.framework_version`; the actual
source identity remains the Git/file hash snapshot. The version is descriptive,
not a substitute for source hashes. Existing evidence is not rewritten; source
relocation will make previous baselines stale. Generate a new campaign after
committing the migration. Keep the framework visible in Git, and close/reopen
MATLAB after changing the layout to avoid old path resolutions.

Known limitations: separate repository publishing, upgrades, a reusable
StrictDoc grammar/template, generic non-Simulink backends, and an independent
reference project's end-to-end validation are future work. The reevaluation
preview still conservatively rejects changes outside the original
`requirements/` document tree. Reports are read-only; the current storage
and simulator constraints still apply. The Qt desktop application is not
part of this release.
