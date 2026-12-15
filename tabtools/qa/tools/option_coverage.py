#!/usr/bin/env python3
# Author: Timothy P Copeland, Karolinska Institutet
"""Per-command OPTION coverage for tabtools.

Self-contained (no external deps, no devkit CLI): it parses each public
command's `.ado` syntax block to recover the option surface, then scans
test_*.do and validation_*.do for direct invocations of each command and
checks for literal option names after the first top-level comma.

An option counts as exercised only inside an actual invocation of its own
command -- a bare token appearing in some other command's test does not count.
The two forwarding wrappers have no option lists of their own.

Usage:
    python3 qa/tools/option_coverage.py [--pkg-dir DIR] [--json]

Exit status is 0 when every public option is exercised. GUI-launching `open`
options use non-launching guard paths where the command exposes one.
"""
from __future__ import annotations

import argparse
import glob
import json
import os
import re
import sys

# Public commands ship a same-named .ado; helpers are _tabtools_*.
HELPER_PREFIX = "_tabtools"
FORWARDING_WRAPPERS = {"table1_tc", "hrcomptab"}
# Every public option is testable; GUI launchers use their parser guard paths.
EXCLUDED = set()


def public_commands(pkg_dir):
    out = []
    for f in sorted(glob.glob(os.path.join(pkg_dir, "*.ado"))):
        base = os.path.basename(f)[:-4]
        if base.startswith(HELPER_PREFIX) or base.startswith("_"):
            continue
        out.append(base)
    return out


def _join_continuations(text):
    """Collapse Stata /// line continuations into single logical lines."""
    out, buf = [], ""
    for ln in text.split("\n"):
        if "///" in ln:
            buf += " " + ln.split("///")[0]
        else:
            buf += " " + ln
            out.append(buf)
            buf = ""
    if buf:
        out.append(buf)
    return out


def _strip_comments(text):
    """Mask quoted text before interpreting comment and continuation markers."""
    # Do not count Stata examples inside strings in embedded scripts.
    text = re.sub(
        r"^[ \t]*(?:python|mata):[ \t]*\n.*?^[ \t]*end[ \t]*$",
        "", text, flags=re.M | re.S,
    )
    # Consume a whole string or comment at once: a literal /* in a title
    # must not hide valid calls up to the next block comment.
    return re.sub(
        r'^[ \t]*\*.*$|"[^"\n]*"|/\*[\s\S]*?\*/|(?<!/)//(?!/).*$',
        " ", text, flags=re.M,
    )


def parse_options(ado_path, cmd):
    """Return {option_name: min_abbrev} parsed from the command's syntax block."""
    with open(ado_path, encoding="utf-8", errors="replace") as source:
        lines = _join_continuations(_strip_comments(source.read()))
    # A dispatch probe can precede the full parser. Include both public
    # stacktab routes but exclude syntax belonging to internal validators.
    programs = {cmd}
    if cmd == "stacktab":
        programs.add("_stacktab_frames")
    options = {}
    public = False
    for line in lines:
        definition = re.match(r"\s*program\s+define\s+(\w+)", line)
        if definition:
            public = definition.group(1) in programs
        if public and re.match(r"\s*syntax\b", line) and "," in line:
            options.update(_option_names(line.split(",", 1)[1]))
    return options


def _option_names(optblob):
    # strip option argument specifications: NAME(...) -> NAME, but remember which
    # had parens (informational only). Tokenize on whitespace, handling (...).
    opts = {}
    i = 0
    n = len(optblob)
    token = ""
    depth = 0
    tokens = []
    for ch in optblob:
        if ch == "(":
            depth += 1
            token += ch
        elif ch == ")":
            depth -= 1
            token += ch
        elif ch in " \t[]" and depth == 0:
            if token:
                tokens.append(token)
                token = ""
        else:
            token += ch
    if token:
        tokens.append(token)
    for tok in tokens:
        m = re.match(r"^([A-Za-z][A-Za-z0-9_]*)(\(.*\))?$", tok)
        if not m:
            continue
        raw = m.group(1)
        # min-abbrev = leading uppercase run (lowercased); if none, full word
        upper = re.match(r"^[A-Z]+", raw)
        name = raw.lower()
        if upper:
            ab = upper.group(0).lower()
        else:
            ab = name
        # skip pure positional keywords (not options); `using` IS counted as
        # part of the surface (it is always exercised) to match the CLI.
        if name in ("if", "in", "weight"):
            continue
        opts[name] = ab
    return opts


def invocation_blobs(cmd, qa_lines):
    """Literal top-level option names on direct calls, including Stata prefixes."""
    call = re.compile(
        r"^\s*(?:(?:cap(?:ture)?|qui(?:etly)?|noi(?:sily)?)\s+)*"
        + re.escape(cmd) + r"(?=\s|,|$)"
    )
    blobs = []
    for line in qa_lines:
        match = call.match(line)
        if not match:
            continue
        # A comma in an if-expression is not the options delimiter. Names
        # inside arguments (including titles and suboptions) are not options.
        tail = re.sub(r'"[^"]*"|`[^\s\x27]*\x27|\$\w+|\$\{\w+\}', ' ', line[match.end():])
        depth = 0
        options = False
        names = []
        for token in re.findall(r"//|[(),]|[a-zA-Z_]\w*", tail):
            if token == "//":
                break
            if token == "(":
                depth += 1
            elif token == ")":
                depth -= 1
            elif depth == 0:
                if token == ",":
                    options = True
                elif options:
                    names.append(token)
        if names:
            blobs.append(" ".join(names))
    return blobs


def option_forms(name, ab):
    forms = set()
    for L in range(len(ab), len(name) + 1):
        forms.add(name[:L].lower())
    forms.add(name.lower())
    return forms


def exercised(name, ab, blob):
    return not option_forms(name, ab).isdisjoint(blob.split())


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pkg-dir", default=None,
                    help="package root (defaults to parent of qa/ holding this tool)")
    ap.add_argument("--json", action="store_true")
    args = ap.parse_args()

    tool_dir = os.path.dirname(os.path.abspath(__file__))       # qa/tools
    qa_dir = os.path.dirname(tool_dir)                           # qa
    pkg_dir = args.pkg_dir or os.path.dirname(qa_dir)            # package root

    qa_files = sorted(
        glob.glob(os.path.join(qa_dir, "test_*.do"))
        + glob.glob(os.path.join(qa_dir, "validation_*.do"))
    )
    qa_lines = []
    for f in qa_files:
        with open(f, encoding="utf-8", errors="replace") as source:
            qa_lines.extend(_join_continuations(_strip_comments(source.read())))

    report = {}
    tot = cov = tot_testable = cov_testable = 0
    commands = public_commands(pkg_dir)
    if not set(commands) - FORWARDING_WRAPPERS:
        ap.error(f"no commands with option declarations in {pkg_dir}")
    for cmd in commands:
        opts = parse_options(os.path.join(pkg_dir, cmd + ".ado"), cmd)
        if not opts:
            if cmd in FORWARDING_WRAPPERS:
                continue
            ap.error(f"cannot identify the option list for {cmd}")
        blob = " ".join(invocation_blobs(cmd, qa_lines)).lower()
        used, missing, excluded_missing = set(), [], []
        for name, ab in opts.items():
            if exercised(name, ab, blob):
                used.add(name)
            elif name in EXCLUDED:
                excluded_missing.append(name)
            else:
                missing.append(name)
        n = len(opts)
        testable = [o for o in opts if o not in EXCLUDED]
        nt = len(testable)
        ct = sum(1 for o in testable if o in used)
        tot += n
        cov += len(used)
        tot_testable += nt
        cov_testable += ct
        report[cmd] = {
            "options": n,
            "exercised": len(used),
            "testable": nt,
            "testable_exercised": ct,
            "testable_pct": round(100 * ct / nt, 1) if nt else 100.0,
            "missing": sorted(missing),
            "excluded": sorted(excluded_missing),
        }

    overall = {
        "options": tot,
        "exercised": cov,
        "raw_pct": round(100 * cov / tot, 1) if tot else 100.0,
        "testable_options": tot_testable,
        "testable_exercised": cov_testable,
        "testable_pct": round(100 * cov_testable / tot_testable, 1) if tot_testable else 100.0,
    }

    if args.json:
        print(json.dumps({"per_command": report, "overall": overall}, indent=1))
    else:
        print(f"{'command':<14}{'opts':>5}{'testable':>9}{'exer':>6}{'pct':>7}  missing")
        for cmd, v in sorted(report.items()):
            miss = ",".join(v["missing"]) if v["missing"] else ("(open)" if v["excluded"] else "")
            print(f"{cmd:<14}{v['options']:>5}{v['testable']:>9}{v['testable_exercised']:>6}"
                  f"{v['testable_pct']:>6}%  {miss}")
        print(f"\nTestable option coverage: {cov_testable}/{tot_testable} "
              f"= {overall['testable_pct']}%  (raw incl. open: {overall['raw_pct']}%)")

    gaps = sum(len(v["missing"]) for v in report.values())
    return 0 if gaps == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
