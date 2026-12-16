# Results Explorer (read-only)

From MATLAB with your project open:

```matlab
[filename, dataFile] = export_results_explorer(runFolder);
web(filename,'-browser');
```

Optional limits: `export_results_explorer(runFolder, 20, 2000)` exports at
most 20 successful traces per test (per logged signal) and 2000 points per
trace. Selection is evenly spaced over successful sample IDs; thinning is
uniform in sample index and may miss extrema. All original MAT evidence is
preserved. All available scalar sample metrics and parameter draws are
exported without thinning. The plots are exploratory and never used for
acceptance decisions. Histograms/CDFs/correlation use finite successful
observations, explicitly showing excluded counts; formal aggregates remain
in the verification report. The extractor supports scalar timeseries and
nested Dataset/struct buses, not multidimensional signals or timetables.
Parameter paths have no unit metadata in the current Monte Carlo schema.

Output: `generated/verification/reports/<RUN_ID>/results.html` and
`results.json`. The JSON is a versioned, UI-neutral derived snapshot that
can be consumed by a future native client. The original manifest is checked
before MATLAB loads the test MAT files and again before publication. This
is not an independent authentication of the extracted JSON or a current
baseline audit. Only use trusted campaign files; MATLAB MAT object loading
is not a sandbox. No changes to the runner or original evidence; no new
Python packages. Existing HTML verification report remains independent.
The extractor currently loads one test MAT at a time; large campaigns will
need streaming/chunked evidence storage and indexed binary signal access.

After extraction the HTML can be opened offline without MATLAB, and the
JSON can be re-rendered with:

```powershell
.\.venv\Scripts\python.exe .\engineering\tools\results_explorer.py render <RUN_FOLDER> <RESULTS_JSON>
```

Tests: `python -m unittest discover -s engineering/tests -p test_results_explorer.py -v`
and `runtests("engineering/tests/test_extract_results_view.m")` in MATLAB.
