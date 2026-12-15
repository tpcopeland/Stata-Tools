"""Start the four concurrent Stata writers for test_datamap_v210_flowshards.

Timothy P Copeland, Karolinska Institutet
"""
import os
from pathlib import Path
import shutil
import subprocess
import time


def run_workers(bar, ledger, plus, workers, calls, timeout=600):
    """Wait for the actual children, including on launch errors and timeout."""
    children = []
    deadline = time.monotonic() + timeout
    worker = "_qa_flowshards_worker.do"
    try:
        for i in range(1, workers + 1):
            job = bar / f"job{i}"
            tmp = job / "tmp"
            tmp.mkdir(parents=True)
            shutil.copyfile(worker, job / worker)
            # Stata batch opens its own log in the worker's directory.
            children.append(subprocess.Popen(
                ["stata-mp", "-b", "do", worker, plus, ledger, f"w{i}",
                 str(bar), str(workers), str(calls)],
                cwd=job, env=dict(os.environ, TMPDIR=str(tmp)),
                stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
            ))
        for child in children:
            if child.wait(timeout=max(0, deadline - time.monotonic())):
                raise RuntimeError(f"Stata worker {child.pid} exited {child.returncode}")
    finally:
        for child in children:
            if child.poll() is None:
                child.kill()
            child.wait()


if __name__ == "__main__":
    from sfi import Macro

    local = Macro.getLocal
    run_workers(Path(local("BAR")), local("PL"), local("plus"),
                int(local("NW")), int(local("NC")))
