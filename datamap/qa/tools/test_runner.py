"""Exercise the datamap lane runner with broken suites in a disposable tree.

Timothy P Copeland, Karolinska Institutet
"""
from pathlib import Path
import os
import re
import shutil
import subprocess
import tempfile


def check_negative_controls(log):
    """Expected gate rejections must not look like failures of the QA run."""
    assert re.search(r"^RESULT: test_dataprobe_v200 .*fail=0$", log, re.M)
    assert re.search(r"^RESULT: test_datamap_v210_flowshards .*fail=0$", log, re.M)
    nested = re.findall(r"^r\(9\);\s+end of do-file", log, re.M)
    flows = re.findall(r"^FAIL flow .*", log, re.M)
    assert not (nested or flows), (len(nested), flows)
    assert len(re.findall(r"^.+: do rc 9 .*dta rc 9 ", log, re.M)) == 15
    assert len(re.findall(r"^Expected rejection: FAIL flow ", log, re.M)) == 3


def main():
    package = Path(__file__).resolve().parents[2]
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        qa = root / "datamap" / "qa"
        shutil.copytree(package, qa.parent, ignore=shutil.ignore_patterns("*.log", "receipts"))
        for name in ("plus", "personal", "tmp"):
            (root / name).mkdir()
        (qa / "profile.do").write_text(
            'set processors 1\n'
            f'sysdir set PLUS "{root}/plus"\nsysdir set PERSONAL "{root}/personal"\n'
        )
        # Exercise the actual dispatch, replacing only the curated list and
        # bodies. Reject truncated, inconsistent or duplicate results and
        # attempts to shadow a command or a private helper.
        runner = qa / "run_all.do"
        cases = {
            "first": "",
            "truncated": "exit 0",
            "short": "",
            "shadow": 'mkdir rogue\ncopy "../dataprobe.ado" "rogue/dataprobe.ado"\nadopath ++ "`c(pwd)\'/rogue"',
            "duplicate": 'local qa_result "RESULT: duplicate tests=1 pass=0 fail=1"\ninclude _qa_result.do',
            "helper": 'mkdir rogue2\ncopy "../_datamap_idnames.ado" "rogue2/_datamap_idnames.ado"\nadopath ++ "`c(pwd)\'/rogue2"',
            "missing": 'quietly findfile _datamap_idnames.ado\nerase "`r(fn)\'"',
            "last": (
                'quietly findfile dataprobe.ado\nassert !strpos("`r(fn)\'", "/rogue/")\n'
                'quietly findfile _datamap_idnames.ado\nassert strpos("`r(fn)\'", "`2\'") == 1'
            ),
        }
        names = " ".join(f"{key}.do" for key in cases)
        source = runner.read_text()
        start = source.index("local quick_suites")
        end = source.index("local core_suites", start)
        runner.write_text(source[:start] + f"local quick_suites {names}\n" + source[end:])
        for key, body in cases.items():
            total = 2 if key == "short" else 1
            (qa / f"{key}.do").write_text(
                f'{body}\nlocal qa_result "RESULT: {key} tests={total} pass=1 fail=0"\n'
                'include _qa_result.do\n'
            )
        command = ["stata-mp", "-b", "do", "run_all.do", "quick"]
        if os.environ.get("STATA_SLOT"):
            command = ["bash", os.environ["STATA_SLOT"], str(qa), *command[3:]]
        subprocess.run(command, cwd=qa, env=dict(os.environ, TMPDIR=str(root / "tmp")),
                       timeout=900, check=False)
        log = (qa / "run_all.log").read_text()
        result = re.findall(r"^RESULT: run_all_quick .*", log, re.M)
        assert result == ["RESULT: run_all_quick tests=8 pass=2 fail=6"], (result, log[-1000:])
        assert re.search(r"^r\(1\);", log, re.M), log[-500:]
        assert re.search(r"^FAILED: missing.do ", log, re.M), log[-1500:]
        assert re.search(r"^PASSED: last.do$", log, re.M), log[-1500:]
        # Render the actual help under a checkout path containing spaces,
        # then verify that an empty file cannot pass on the log header alone.
        spaced = root / "checkout with spaces" / "datamap"
        shutil.copytree(qa.parent, spaced)
        render_cmd = [*command[:-2], "test_help_render.do"]
        if os.environ.get("STATA_SLOT"):
            render_cmd[2] = str(spaced / "qa")
        render_log = spaced / "qa" / "test_help_render.log"
        render_results = []
        # The documentation suite runs with linesize 255. Check the
        # broken-markup control under both default and wide output.
        for case in ("default", "wide", "empty"):
            if case == "wide":
                with (spaced / "qa" / "profile.do").open("a") as profile:
                    profile.write("set linesize 255\n")
            if case == "empty":
                (spaced / "dataqa.sthlp").write_text("")
            render_log.unlink(missing_ok=True)
            subprocess.run(render_cmd, cwd=spaced / "qa",
                           env=dict(os.environ, TMPDIR=str(root / "tmp")),
                           timeout=900, check=False)
            contents = render_log.read_text()
            render_results.extend(re.findall(r"^RESULT: test_help_render .*", contents, re.M))
        assert render_results == [
            "RESULT: test_help_render tests=2 pass=2 fail=0",
            "RESULT: test_help_render tests=2 pass=2 fail=0",
            "RESULT: test_help_render tests=2 pass=1 fail=1",
        ], render_results
        # Timing suites must run their fixture checks even on fast machines.
        broken = runner.read_text()
        start = broken.index("local benchmark_suites")
        end = broken.index("local suites ", start)
        runner.write_text(broken[:start] + "local benchmark_suites empty.do skipped.do\n" + broken[end:])
        for key, counts in [("empty", "tests=0 pass=0 fail=0"),
                            ("skipped", "tests=1 pass=1 fail=0 skip=1")]:
            (qa / f"{key}.do").write_text(
                f'local qa_result "RESULT: {key} {counts}"\ninclude _qa_result.do\n'
            )
        subprocess.run([*command[:-1], "benchmark"], cwd=qa,
                       env=dict(os.environ, TMPDIR=str(root / "tmp")),
                       timeout=900, check=False)
        log = (qa / "run_all.log").read_text()
        assert "RESULT: run_all_benchmark tests=2 pass=0 fail=2" in log, log[-900:]
        # Exercise the actual shared setup, teardown and partitioning.
        # Each good suite checks the runner passed in its own install.
        heavy = ["test_dataprobe_v1106", "test_datamap_v210_dataqa_core"]
        examples = "test_datamap_documentation_examples"
        cases = [*cases, *heavy, examples]
        names = " ".join(f"{key}.do" for key in cases)
        source = runner.read_text()
        start = source.index("local quick_suites")
        end = source.index("local core_suites", start)
        runner.write_text(source[:start] + f"local quick_suites {names}\n" + source[end:])
        for key in cases:
            (qa / f"{key}.do").write_text(
                'clear all\ndo _datamap_qa_install.do "`2\'"\n'
                'local plus : sysdir PLUS\nassert "`plus\'" == "`2\'"\n'
                f'local qa_result "RESULT: {key} tests=1 pass=1 fail=0"\n'
                'include _qa_result.do\n'
            )
        assigned = []
        for k in (1, 2):
            subprocess.run([*command, f"{k}:2"], cwd=qa,
                           env=dict(os.environ, TMPDIR=str(root / "tmp")),
                           timeout=900, check=True)
            log = (qa / "run_all.log").read_text()
            shard = re.findall(r"^SHARD_FILE: (.+)$", log, re.M)
            assert f"{heavy[k - 1]}.do" in shard, shard
            if k == 1:
                assert f"{examples}.do" in shard, shard
            assigned.extend(shard)
            assert shard and f"RESULT: run_all tests={len(shard)} pass={len(shard)} fail=0 skip=0" in log, log[-1000:]
        assert sorted(assigned) == sorted(names.split())
        # Stata may reuse the same tempfile name after a do-file returns.
        # Direct invocations must leave both sysdirs intact for the next run.
        (qa / "direct.do").write_text(
            'clear all\ndo _datamap_qa_install.do\n'
            'local qa_result "RESULT: direct tests=1 pass=1 fail=0"\n'
            'include _qa_result.do\n'
        )
        guard = root / "tmp" / "memory_map.md"
        guard.write_text("unrelated file")
        # Both safety checks clean up a global before recording the
        # outcome. A successful cleanup must not erase a failing assertion.
        safety = qa / "test_datamap_v210_safety.do"
        damaged = safety.read_text()
        for assertion in ('assert phase[1] == "build"',
                          'assert status == "error" & worker == "w1" & run == "wk"'):
            assert damaged.count(assertion) == 1
            damaged = damaged.replace(assertion, "assert 0")
        safety.write_text(damaged)
        (qa / "pair.do").write_text(
            'local old : sysdir PLUS\nlocal personal : sysdir PERSONAL\n'
            'forvalues i=1/2 {\n    do direct.do\n'
            '    local new : sysdir PLUS\n    local other : sysdir PERSONAL\n'
            '    assert "`old\'" == "`new\'" & "`personal\'" == "`other\'"\n}\n'
            'do test_regressions.do\ncapture noisily do test_datamap_v210_safety.do\n'
            'assert _rc == 1\ndisplay "PAIR_OK"\n'
        )
        subprocess.run([*command[:-2], "pair.do"], cwd=qa,
                       env=dict(os.environ, TMPDIR=str(root / "tmp")),
                       timeout=900, check=True)
        log = (qa / "pair.log").read_text()
        assert re.search(r"^PAIR_OK$", log, re.M), log[-900:]
        safety_log = safety.with_suffix(".log").read_text()
        assert re.findall(r"^FAIL \(rc 9\): (S[56]) ", safety_log, re.M) == ["S5", "S6"]
        assert re.search(r"^RESULT: test_datamap_v210_safety .*fail=2$", safety_log, re.M)
        assert guard.read_text() == "unrelated file"
        assert not list((root / "tmp").glob("St*_plus"))
        assert not list((root / "tmp").glob("St*_personal"))
        leftovers = [p.name for p in (root / "tmp").iterdir()
                     if p.name.endswith("_qa") or p.suffix == ".md" and p != guard]
        assert not leftovers, leftovers
        # Check the combined batch log, including the two real suites'
        # intentionally failing generated do-files and flow gates.
        runner.write_text(source[:start] + "local quick_suites test_dataprobe_v200.do "
                          "test_datamap_v210_flowshards.do\n" + source[end:])
        (qa / "run_all.log").unlink(missing_ok=True)
        subprocess.run(command, cwd=qa, env=dict(os.environ, TMPDIR=str(root / "tmp")),
                       timeout=900, check=True)
        log = (qa / "run_all.log").read_text()
        assert "RESULT: run_all_quick tests=2 pass=2 fail=0" in log, log[-1000:]
        check_negative_controls(log)
        print("Runner caught broken suites and verified recovery, sharding, and direct runs.")


if __name__ == "__main__":
    main()
