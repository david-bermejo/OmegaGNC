# Studio campaign telemetry v1

Install into OmegaGNC or another supported framework project. Close any running campaign and MATLAB before applying. Use the actual project virtual environment.

```powershell
& "C:\Users\dbermejos\Desktop\OmegaGNC\.venv\Scripts\python.exe" .\install_progress.py --project "C:\Users\dbermejos\Desktop\OmegaGNC"
& "C:\Users\dbermejos\Desktop\OmegaGNC\.venv\Scripts\python.exe" .\install_progress.py --project "C:\Users\dbermejos\Desktop\OmegaGNC" --apply
```

The first command is read-only. The installer checks all insertion anchors and supports both historical serial and newer parallel APIs, in flat and vendored layouts. It refuses incompatible anchors, partial/repeated installations or an existing backup directory. Original files are copied outside the project to `<project>_progress_backup`. No signatures, sampling rules, modes or evidence schemas change. Commit the four changed files before running a new baseline. Reopen the project and run `assertSuccess(runtests)`; optional extra helper test: `assertSuccess(runtests('ABSOLUTE_PATH/test_studio_campaign_progress.m'))` from an open project.

Telemetry is active only if Studio provides `ENGINEERING_STUDIO_CONTROL` (private temporary directory for the run). Events are emitted on stdout with `STUDIO_PROGRESS:` followed by JSON v1. The plan reports test count and sum of planned samples. Each test begins and ends; each serial MC sample reports completion after the attempt (OK or ERROR), not at start. Missing MC events in a completed test count as unreported slots, not successful runs. Pauses happen before the next test or serial sample, or before report finalization. A parallel MC batch cannot be paused until it returns. A pause lease is refreshed by Studio every two seconds and expires after 30 seconds; if Studio disappears the gate releases rather than remaining blocked. Pause retains MATLAB process and memory; it is not checkpointing or resumption after application restart. The original progress extension does not alter accelerated execution. The optional cancellation protocol is described in STUDIO_CANCELLATION.md. Logs and live telemetry are not verification evidence. Final results are the archived reports and manifest.

Manual acceptance: run a serial Monte Carlo campaign through Studio; request pause during a sample, confirm it waits for the boundary and then displays Paused, verify counters stop, resume, confirm remaining samples run and a finalized archive is opened. Request and withdraw a pause before it is acknowledged. Verify normal command-line campaigns still run without telemetry. For modern parallel API use two workers and check test-level progress and boundary pause; there is no per-worker ETA. MATLAB runtime validation is required.
