# Standalone verification report

This read-only reporting layer uses the archived Verification_Report.xlsx and
requirements.json of a completed verification campaign. The pinned project
openpyxl dependency is sufficient. No MATLAB execution, server or network is
needed to open the generated HTML.

From MATLAB with your project open:

```matlab
filename = export_verification_html(runFolder);
web(filename, '-browser');
```

Without an explicit run folder, the most recent folder containing a manifest
is selected. An invalid or incomplete manifest is rejected. From PowerShell in
the project root:

```powershell
.\.venv\Scripts\python.exe .\engineering\tools\verification_html.py .\generated\verification\runs\<RUN_ID>
```

Output: `generated/verification/reports/<RUN_ID>/index.html`. The HTML report
is written atomically outside the evidence directories. It validates archived
artifact hashes with the existing audit module before and after generation.
A report is a derived view, not a new verification campaign or a current
baseline audit. It never promotes historical PASS to formal approval.

The report shows historical coverage, RVM, requirements, criteria, test
specifications, declared design elements and traceability. The design view does
not resolve Simulink blocks. Monte Carlo sample counts/seeds are specification
values, not counts of successful samples. Actual signal plots and distribution
plots require a future export of archived MAT evidence. No changes to the
campaign runner or models are needed.

Python tests: `.\.venv\Scripts\python.exe -m unittest discover -s engineering/tests -p test_verification_html.py -v`.

## Digital thread

The new Digital thread section renders the actual archived StrictDoc JSON,
not the raw MATLAB dependency graph. Requirements are layered by Derives
relationships; criteria, declared design elements and tests occupy separate
semantic groups. Arrows run from parent to child (the inverse direction of
StrictDoc Parent declarations). Duplicate edges are deduplicated and missing
endpoints are reported. The report remains a single self-contained HTML file.

Select a node for its fields, historical status, links and check counts. Use
Related neighborhood for bidirectional exploration and Potential semantic
impact for downstream traversal. Design elements first include their allocated
requirements. This is a hypothetical semantic reachability view, not a
comparison with the current configuration. Hidden nodes/edges reflect filters;
large views are capped at 250 displayed nodes with a visible warning.
Diagnostic results are not used in criterion status. Design declarations are
not re-resolved. Technical file dependencies and live audit overlays are
outside the scope of this version. No new package, server or MATLAB changes.

Tests: `python -m unittest discover -s engineering/tests -p test_digital_thread.py -v`.

The TestCases table includes the normalized adapter name when present in the
archived workbook. Older workbooks without the optional column remain readable.
