#!/usr/bin/env python3
"""Run the two disjoint qba QA lanes in isolated Stata processes on Linux."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import fcntl
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

PACKAGE = Path(__file__).resolve().parents[2]


def results(log, expected):
    """Stata batch can exit zero even when its do-file fails."""
    # Read each result together with its own status. Separating the two
    # lists would accept out-of-order reports and statuses after the summary.
    markers = re.findall(r"^[ \t]*((?:RESULT|PASSED|FAIL(?:ED)?|SKIP(?:PED)?):.*)$", log, re.M)
    n = len(expected)
    summary = f"RESULT: run_all tests={n} pass={n} fail=0 skip=0"
    if not n or len(markers) != 2 * n + 1 or markers[-1] != summary:
        raise ValueError("incomplete or conflicting lane report")
    if re.search(r"^r\([1-9]\d*\);", log.rsplit(summary, 1)[1], re.M):
        raise ValueError("Stata failed after the summary")
    remaining = set(expected)
    total = 0
    for line, status in zip(markers[:-1:2], markers[1::2]):
        match = re.fullmatch(r"RESULT: (\S+) tests=([1-9]\d*) pass=\2 fail=0(?: skip=0)?", line)
        if not match or match[1] not in remaining or status != f"PASSED: {match[1]}.do":
            raise ValueError(f"unexpected suite result or status {line!r}, {status!r}")
        remaining.remove(match[1])
        total += int(match[2])
    return total


def partition(names):
    """Put the slow documentation run with the external comparisons."""
    reference = {name for name in names
                 if name.startswith("crossval_") or name == "test_qba_documentation_examples"}
    return names - reference, reference


def slot_directory():
    """Use one lock directory even for workers with different TMPDIRs."""
    configured = os.environ.get("QBA_STATA_SLOT_DIR")
    if configured:
        locks = Path(configured).expanduser().resolve()
    else:
        uid = os.getuid()
        runtime = Path("/run/user") / str(uid)
        if not runtime.is_dir() or runtime.stat().st_uid != uid:
            runtime = Path("/tmp") / f"qba-qa-{uid}"
            runtime.mkdir(mode=0o700, exist_ok=True)
            if runtime.is_symlink() or runtime.stat().st_uid != uid:
                raise ValueError("unsafe fallback lock directory")
        locks = runtime / "stata-slots"
    locks.mkdir(mode=0o700, parents=True, exist_ok=True)
    return locks


def run_lane(root, lane, slot, expected):
    work = root / lane
    qa = work / "qba" / "qa"
    # Both workers run exactly the same package snapshot.
    shutil.copytree(root / "source", work)
    for folder in ("plus", "personal", "tmp"):
        (work / folder).mkdir()
    (qa / "profile.do").write_text(
        f'set processors 1\nsysdir set PLUS "{work}/plus/"\n'
        f'sysdir set PERSONAL "{work}/personal/"\n'
    )
    locks = slot_directory()
    with (locks / f"slot{slot}.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        start = time.monotonic()
        subprocess.run(["stata-mp", "-b", "do", "run_all.do", "_" + lane], cwd=qa,
                       env=dict(os.environ, STATATMP=str(work / "tmp")), check=True)
    log = (qa / "run_all.log").read_text(errors="replace")
    checks = results(log, expected)
    print(f"{lane} passed {len(expected)} suites and {checks} tests in {time.monotonic()-start:.1f}s")
    return len(expected), checks


def main():
    start = time.monotonic()
    root = Path(tempfile.mkdtemp(prefix="qba-qa-"))
    try:
        for folder in ("qba", "_data", "tabtools"):
            shutil.copytree(PACKAGE.parent / folder, root / "source" / folder,
                            ignore=shutil.ignore_patterns("*.log", "*.smcl", "run_all_status.txt",
                                                         "__pycache__", "profile.do"))
        # Check the Stata inventory against the snapshot before either job runs.
        names = {p.stem for p in (root / "source" / "qba" / "qa").glob("*.do")
                 if p.stem.startswith(("test_", "validation_", "crossval_"))}
        groups = partition(names)
        with ThreadPoolExecutor(max_workers=2) as pool:
            jobs = [pool.submit(run_lane, root, lane, i, groups[i])
                    for i, lane in enumerate(("main", "reference"))]
            counts = [job.result() for job in jobs]
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"QA failed ({error}). Inspect {root}/{{main,reference}}/qba/qa/run_all.log",
              file=sys.stderr)
        return 1
    shutil.rmtree(root)
    suites, checks = map(sum, zip(*counts))
    print(f"Full QA passed {suites} suites and {checks} tests in {time.monotonic()-start:.1f}s")
    return 0


if __name__ == "__main__":
    sys.exit(main())
