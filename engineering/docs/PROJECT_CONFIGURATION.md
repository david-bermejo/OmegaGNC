# Engineering project configuration (v1)

`engineering.toml` describes the engineering framework's project-specific
settings. `matlab.toml` continues to manage MATLAB's project paths and
Simulink cache/code-generation folders. Neither file replaces the other.

```toml
schema_version = 1
[project]
name = "ThermalControl"
[paths]
requirements = "specification"
artifacts = "output"
```

Paths are relative to the project root and cannot escape it. Output must
not overlap the requirements directory, framework source or reserved
locations. When the project root contains Git metadata, the output tree
must be ignored and contain no tracked files. Add `output/` to `.gitignore`
before using the example. Do not ignore `engineering.toml`. If moving the
artifact tree, old evidence is not migrated; pass an explicit old run path
to the audit/report functions to access existing runs. New reports use the
configured output directory. Reports retain the historical run identifier;
avoid mixing unrelated projects' artifact trees.

A missing configuration file selects the legacy paths. A present invalid
configuration raises an error, including an unknown key or version.
`engineering_project_config()` returns resolved absolute paths in MATLAB.
The Python CLI exposes the same contract without MATLAB:

```powershell
.\.venv\Scripts\python.exe .\engineering\tools\engineering_config.py .
```

The resolver uses standard-library `tomllib` (Python 3.11+). The bootstrap
Python interpreter defaults to the project venv (`.venv/Scripts/python.exe`
on Windows, `.venv/bin/python` on Linux/macOS). To override it, set an
absolute executable path before invoking the framework, for example:

```matlab
setenv('ENGINEERING_PYTHON','C:\Engineering\venv\Scripts\python.exe');
cfg = engineering_project_config();
```

Use the actual path on your machine (single backslashes in MATLAB strings).
StrictDoc defaults to the executable beside the selected interpreter. To
override it, declare `[tools]` and `strictdoc = "path/to/strictdoc.exe"`
(relative to the project root or absolute). Install the project's existing
Python dependencies into the selected interpreter environment. There is no
new third-party dependency. The resolver is invoked on demand; no persistent
configuration cache is used. The resolver is located relative to the installed
framework at `engineering/tools/engineering_config.py`. The project supplies
its own Python environment.

New campaigns save the effective resolved configuration in `environment.mat`
and include it in the existing evidence hashes. The campaign uses one
resolved configuration for export and provenance. The existing Git-based
source audit detects changes to versioned TOML; this does not authenticate
external executables or establish equivalence between virtual environments.
Do not change tool settings or project sources during an operation.

The local process backend supports project-specific simulation adapters. Its
workers inherit the project source paths, including the vendored framework.
Simulink cache/code-generation paths remain configured by `matlab.toml`.
The Python standalone reporting CLI retains its old default output layout;
MATLAB passes configured report paths explicitly.

## Validation

```powershell
.\.venv\Scripts\python.exe -m unittest discover -s engineering/tests -p 'test_*.py' -v
```

```matlab
cfg = engineering_project_config();
disp(cfg)
assertSuccess(runtests("engineering/tests/test_engineering_project_config.m"));
assertSuccess(runtests);
export_requirements();
```

Use a normal project campaign to verify the configured storage paths, then
render the reports from its archived run. The default configuration does
not move any files or change the verification algorithms.
