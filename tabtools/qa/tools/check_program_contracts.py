#!/usr/bin/env python3
"""Audit shipped Stata program declarations and varabbrev wrappers.

Package: tabtools
Purpose: Release-contract QA support
Author: Timothy P Copeland, Karolinska Institutet
"""

from __future__ import annotations

import argparse
import re
from pathlib import Path


PROGRAM_RE = re.compile(
    r"^program\s+(?:define\s+)?(?P<name>[A-Za-z_][A-Za-z0-9_]*)"
    r"(?P<suffix>\s*,.*)?$",
    re.IGNORECASE,
)
CLASS_RE = re.compile(r",\s*(?:rclass|eclass|nclass)\b", re.IGNORECASE)
RC_SAVE_RE = re.compile(
    r"\blocal\s+[A-Za-z_][A-Za-z0-9_]*\s*=\s*_rc\b", re.IGNORECASE
)


def program_blocks(path: Path) -> list[tuple[str, str, str]]:
    """Return (name, declaration, source segment) for each Stata program."""
    lines = path.read_text(encoding="utf-8").splitlines()
    starts: list[tuple[int, str, str]] = []
    for index, line in enumerate(lines):
        declaration = line.strip()
        match = PROGRAM_RE.fullmatch(declaration)
        if match:
            starts.append((index, match.group("name"), declaration))

    blocks: list[tuple[str, str, str]] = []
    for position, (start, name, declaration) in enumerate(starts):
        stop = starts[position + 1][0] if position + 1 < len(starts) else len(lines)
        blocks.append((name, declaration, "\n".join(lines[start:stop])))
    return blocks


def audit(pkg_dir: Path) -> tuple[int, list[str], list[str]]:
    class_missing: list[str] = []
    wrapper_missing: list[str] = []
    program_count = 0

    for ado_path in sorted(pkg_dir.glob("*.ado")):
        for name, declaration, block in program_blocks(ado_path):
            program_count += 1
            identity = f"{ado_path.name}:{name}"
            lower_block = block.lower()

            if not CLASS_RE.search(declaration):
                class_missing.append(identity)

            has_save = "c(varabbrev)" in lower_block
            has_off = "set varabbrev off" in lower_block
            has_capture = "capture noisily {" in lower_block
            has_rc = RC_SAVE_RE.search(block) is not None
            has_restore = any(
                "set varabbrev " in line.lower()
                and "set varabbrev off" not in line.lower()
                for line in block.splitlines()
            )
            has_conditional_rc = any(
                line.strip().lower().startswith("if ") and "rc" in line.lower()
                for line in block.splitlines()
            )
            has_rc_exit = any(
                re.search(r"\b(?:exit|error)\b", line, re.IGNORECASE)
                and "rc" in line.lower()
                for line in block.splitlines()
            )
            has_exit = has_conditional_rc and has_rc_exit
            block_lines = block.splitlines()
            has_unguarded_success_exit = False
            for line_number, line in enumerate(block_lines):
                stripped = line.strip()
                if stripped.startswith(("*", "//")):
                    continue
                if not re.search(r"\bexit\s*(?://.*)?$", stripped, re.IGNORECASE):
                    continue
                prior = "\n".join(block_lines[max(0, line_number - 3) : line_number]).lower()
                if "set varabbrev " not in prior:
                    has_unguarded_success_exit = True
                    break

            if not all((has_save, has_off, has_capture, has_rc, has_restore, has_exit)) or has_unguarded_success_exit:
                wrapper_missing.append(identity)

    return program_count, class_missing, wrapper_missing


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("pkg_dir", type=Path)
    parser.add_argument("--status-file", required=True, type=Path)
    args = parser.parse_args()

    program_count, class_missing, wrapper_missing = audit(args.pkg_dir)
    # 131 since 1.2.0 (2026-11-19 audit): _effecttab_ucut, _regtab_ambscale,
    # _tabcell_barevar.
    # 128 since smallcells() in comptab and puttab (1.2.0): _comptab_sc_rates,
    # _comptab_sc_vertical, _puttab_sc_parse and _puttab_sc_apply.
    # 124 since texopts() (2026-10-31): _tabtools_texopts.
    # 123 since LaTeX export (2026-10-31): _tabtools_latex_write.
    # 122 since the 1.0.0 SSC pass: _tabtools_export_done (the shared
    # "Exported r rows x c cols" completion line).
    # 121 since the removal of corrtab (first SSC release, 1.0.0); the history
    # below is the count when each helper was added, before that removal.
    # 122 since 2.6.4: _desctab_misscell (the Missing-row cell of desctab).
    # 121 since 2.6.3: _tabtools_export_hint (the failed-export hint).
    # 120 since 2.6.2: _tabtools_collect_atmatrix, _tabtools_st_timescale, and
    # _tabtools_fvterm_label with its _tabtools_fvterm_atrow and
    # _tabtools_fvterm_num (margins at() and interaction row labels).
    # 115 since 2.6.0: _tabtools_fmt_pct (the shared percentage display rule).
    # 114 since _tabtools_fitcount_rec (fitcount's string records as r()
    # macros, so collect stores them whatever their length).
    # 113 since round 2 after 2.4.0 (agent R1): _regtab_bnotes (the fit's own
    # constraint notes), _regtab_classes, _regtab_fitrec, _regtab_mincount,
    # and _regtab_keys (frame(, flat keys)).
    # 108 since 2.4.0 dev review 3: _regtab_cmdsets (cmdset column order).
    # 107 since 2.4.0 dev review: _regtab_activeb (active-fit e(b) markers).
    # 106 since 2.4.0 dev wave 2: _regtab_collabels (transpose collabels()).
    # 105 since 2.4.0 dev: the regtab.ado split moved seven blocks of regtab's
    # main program to _regtab_mstats, _regtab_remeta, _regtab_flatten,
    # _regtab_relabel, _regtab_statrows, _regtab_methods, _regtab_addrow, and
    # added _regtab_fvbase (the other _regtab_* helpers moved to their own
    # files and still count once each).
    # 97 since 2.3.1: regtab helpers _regtab_unwrap, _regtab_statspec,
    # _regtab_cellnote, _regtab_estats, _regtab_addcol, _regtab_frameopts.
    # 91 since 2.3.0: tabcell, ratetab, outtab and their helpers, fitcount,
    # flat frames, session settings (_tabtools_set*), stacktab frames.
    # 76 since 2.1.20: _tabtools_companion_id (paired output provenance).
    # 75 since 2.1.18: _tabtools_xlsx_deferred_styles (direct-XML cell styles).
    # 74 since the codex audit of 2026-09-26 (C8): stacktab's substring
    # suboption scanner _stacktab_get_subopt was replaced by a Mata tokenizer.
    # 130 since 1.2.1 (S2): the dead _tabtools_xlsx_read moved to qa/tools/.
    # 134 since 1.2.2: _outtab_optlevel, _outtab_ccmark, _comptab_fn_check,
    # _stratetab_fn_check.
    # 135 since 1.2.3: _tabtools_levels.
    # 137 since 1.2.4: _tabtools_validate_outputs and _ratetab_check_saving.
    passed = program_count == 137 and not class_missing and not wrapper_missing
    verdict = "PASS" if passed else "FAIL"
    summary = (
        f"{verdict} programs={program_count} class_missing={len(class_missing)} "
        f"wrapper_missing={len(wrapper_missing)}"
    )
    args.status_file.write_text(summary + "\n", encoding="utf-8")
    print(summary)
    for identity in class_missing:
        print(f"CLASS MISSING: {identity}")
    for identity in wrapper_missing:
        print(f"VARABBREV WRAPPER MISSING: {identity}")
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
