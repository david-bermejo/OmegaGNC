"""Bounded local MATLAB batch launcher for Monte Carlo qualification.
No MATLAB Engine, external Python packages or parallel toolbox required.
"""
import argparse
import concurrent.futures
import json
import os
from pathlib import Path
import subprocess
import time


def command(executable, directory):
    args = [str(executable)]
    if os.name == 'nt':
        args.append('-wait')
    return args + ['-singleCompThread', '-sd', str(directory), '-batch',
                   "addpath(getenv('ENGINEERING_MC_CODE')); mc_benchmark_worker"]


def launch(executable, code, directory):
    directory = Path(directory).resolve()
    env = dict(os.environ, ENGINEERING_MC_CODE=str(code),
               ENGINEERING_MC_JOB=str(directory))
    start = time.perf_counter()
    result = {'directory': str(directory), 'returncode': -1, 'error': ''}
    try:
        with (directory / 'worker.log').open('wb') as log:
            proc = subprocess.run(command(executable, directory), cwd=directory,
                                  env=env, stdout=log, stderr=subprocess.STDOUT,
                                  check=False)
        result['returncode'] = proc.returncode
        if proc.returncode == 0 and not (directory / 'result.mat').is_file():
            result['returncode'] = -1
            result['error'] = 'MATLAB exited without producing result.mat'
    except OSError as exc:
        result['error'] = str(exc)
    result['seconds'] = time.perf_counter() - start
    return result


def run(request):
    directories = [Path(p).resolve() for p in request['worker_dirs']]
    if not directories or len(set(directories)) != len(directories):
        raise ValueError('Worker directories must be nonempty and distinct')
    if any(not (p / 'job.mat').is_file() or (p / 'result.mat').exists()
           for p in directories):
        raise ValueError('Each worker needs a fresh job directory')
    limit = request.get('max_workers', len(directories))
    if type(limit) is not int or not 1 <= limit <= len(directories):
        raise ValueError('max_workers must be an integer between one and the number of jobs')
    start = time.perf_counter()
    with concurrent.futures.ThreadPoolExecutor(max_workers=limit) as pool:
        futures = [pool.submit(launch, request['matlab'], request['code'], d)
                   for d in directories]
        results = [f.result() for f in futures]
    return {'seconds': time.perf_counter()-start, 'max_workers': limit, 'workers': results,
            'ok': all(r['returncode'] == 0 for r in results)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('request', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    request = json.loads(args.request.read_text(encoding='utf-8-sig'))
    result = run(request)
    args.output.write_text(json.dumps(result, indent=2), encoding='utf-8')
    return 0 if result['ok'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
