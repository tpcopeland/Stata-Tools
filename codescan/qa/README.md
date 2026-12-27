# codescan QA

Tests, validation, and release checks for the `codescan` package (`codescan`, `codescan_describe`). The suite follows the house QA layout: a flat `qa/` root, files named by concern then command, one curated lane runner, and a shared install scaffold.

## How to run

```bash
cd codescan/qa
stata-mp -b do run_all.do            # full lane (default release gate)
stata-mp -b do run_all.do quick      # fast dev loop
stata-mp -b do run_all.do core       # all validation + adversarial, no install/docs
stata-mp -b do run_all.do crossval   # public-data parity with official ICD tools
stata-mp -b do crossval_codescan_icd10.do  # one suite standalone
```

The runner and the suites write logs in `qa/`, so concurrent runs of the same lane can corrupt each other. For a trusted result, run the lane from a scratch copy of the repository layout that starts without copied `qa/*.log` files, then read the sentinel:

```bash
grep '^RESULT:' run_all.log
```

`run_all.do` sources `_codescan_qa_common.do` and calls `_codescan_qa_bootstrap`, which sandboxes `PLUS`/`PERSONAL` under `c(tmpdir)` and installs the local package copy. Every suite sources the same scaffold and calls the same bootstrap, so running one file standalone sandboxes the install too rather than mutating the developer's real adopath. The bootstrap is idempotent, so the lane re-entering it per suite is harmless.

The bootstrap returns `r(owner)`, which is `1` only for the caller that actually created the sandbox. Each suite passes it to `_codescan_qa_restore` just before publishing its handshake, so a suite run standalone puts `PLUS`/`PERSONAL` back where it found them and drops the scaffold globals, while a suite running inside `run_all.do` leaves the lane's shared sandbox alone. `run_all.do` restores its own saved values at the end regardless.

`test_codescan_install_docs.do` is the one deliberate exception: it builds its own `PLUS`/`PERSONAL`/work sandbox and `cd`s into it, because its whole purpose is to exercise the package as a freshly installed user sees it.

The last line of a run is the aggregate sentinel:

```
RESULT: run_all_full tests=N pass=N fail=0
```

Gate on that line, not on the shell exit status — `stata-mp -b do` exits 0 even when the do-file ends in `r(1)`. An absent or malformed sentinel is itself a failure, and a crashed runner cannot fake one. Each suite also publishes its name and counters back to the runner; a missing report, zero-test report, counter mismatch, or nonzero reported failure makes the lane red even when the suite do-file itself returns 0.

## Conventions

archetypes: A5

- Every suite ends with `RESULT: <name> tests=N pass=N fail=N`, publishes the
  same counters through `_codescan_qa_publish`, and exits 1 on any failure.
  The runner verifies both the handshake and its counter arithmetic; the log
  parser keys on the displayed result line.
- No decorative display lines; `**#`/`**##` bookmarks mark sections.
- Test data is built inline (seeded `input` blocks / generators), except the fixed public Stata Press ICD-10 fixture loaded at runtime by the two public-data suites; no `.dta` fixtures are tracked. Generated `.dta`/`.xlsx`/`.csv`/`.log` artifacts land at the `qa/` root and are gitignored.
- Paths are derived from `c(pwd)` — nothing hardcodes a home, repo, or `/tmp/`
  path. Fixed `/tmp/` filenames are shared by every checkout and every
  concurrent run, so residue from an earlier run reads as this run's output;
  they also escaped the `qa/`-root cleanup in `run_all.do`.
- A suite that changes a session setting restores it **outside** the captured
  block, after saving `_rc`. Restoring before the `if _rc == 0` verdict would
  reset `_rc` and make the test pass unconditionally.
- Every suite ends with a settings-hygiene test asserting `c(level)`,
  `c(varabbrev)` and `c(pwd)` match what it started with, so a leak cannot
  cascade silently into the suites that run after it.
- `run_all.do` separately restores the caller's original `PLUS`, `PERSONAL`,
  `more`, and `varabbrev` settings and drops its temporary QA globals.

## Dependencies

### Python + openpyxl

`validation_codescan_output.do` (core and full lanes) shells out to `tools/check_codescan_artifacts.py`, which needs `python3` with **openpyxl**:

```bash
pip install --break-system-packages openpyxl
```

The suite probes for it and exits `499` when it is missing — it does not skip. The `quick` lane has no Python dependency.

### Public Stata Press ICD-10 data

`crossval_codescan_icd10.do` and `validation_codescan_public_known_answers.do` load the fixed public Release 17 `australia10.dta` fixture over HTTPS. Network or source failure is a hard failure, not a skip; the fixed URL prevents a later Stata release from silently changing the known answers.

## File index

### Functional and regression tests

| File | Covers |
|---|---|
| `test_codescan.do` | Core `codescan` behaviour: basic/regex/prefix modes, time windows, collapse, labels, `replace`, `noisily`, `if`/`in`, return values, edge cases, error handling |
| `test_codescan_v1_fixes.do` | Regression guards for the v1.0.2-v1.3.0 fixes: varabbrev restore, collapse `if`/`in`, `countdate` tag logic, name collision, missing `id`, cleanup, `codescan_describe`, `frame()`, `preserve`, `tostring`, `nodots` |
| `test_codescan_errors.do` | Error paths: `define()`/`codefile()` grammar, window and `level()` bounds, output-name collisions, extension and file-existence rejection |
| `test_codescan_functional.do` | Extended functional coverage: `alldates`, `detail`, `countmode`, exclusions, codefile DTA, merge semantics, `save()`, co-occurrence, boundary name lengths, data preservation |
| `test_codescan_edge_cases.do` | `frame()`/`export()`/`graph` output, codefile edge cases, co-occurrence, single-obs and degenerate windows, extended `codescan_describe` and merge cases |
| `test_codescan_install_verify.do` | `which` resolves both commands after `net install`; README example runs; v1.4.1 regressions |
| `test_codescan_coverage.do` | Consolidated coverage: window boundaries, label/date/type contracts, `r()` surface, v1.4.2 fixes, `saving()`/`format()`/`export()` content, cross-variable exclusion |
| `test_countrows.do` | `countrows`/`countmode` counting semantics |
| `test_mata_opt.do` | Mata fast-path semantics. Every block compares codescan against a naive Stata-level oracle (one `ustrregexm()` per cell, no memoization, no early exit) on an immutable reloaded fixture, so the optimizations must reproduce a brute-force scan exactly: row-level, collapse, merge, `countmode` (`total_hits` vs `positive_units`), nested/overlapping conditions, multi-window sensitivity **and** its `r(sensitivity_n)` denominators, describe vs a `reshape`+`levelsof` tabulation, `nodots` invariance, first-slot vs `allslots` detail, prefix, `nocase`, co-occurrence, and `matched_code` first-hit order |
| `test_codescan_regressions.do` | Fixed-bug regression guards, including regex-escape-safe `nocase`, merge row order, non-mutating `tostring`, arbitrary and long describe row names, prefix validation, path guards, the 4.0.1 audit fixes: `saving()`+`merge` tempvar leak (T32), mata-clear self-heal (T33), case-variant duplicate names (T34), datetime `date()`/`refdate()` rejection (T35), merge fully-excluded-id missing (T36), reloaded regex validator still rejects invalid patterns post-clear (T37), an extension-less `saving()` refused *before* `export()` writes (T39), and the 4.1.4 review fixes: a failed side effect after `collapse` keeps the collapsed result instead of leaving only `id()` (T40) and unusable describe row names are aliased rather than silently replaced by `r1`/`r2`, with `r(chapter_#)` carrying the exact character (T41, mirrored by T42) |
| `test_codescan_v208.do` | v2.0.8: `label()` backslash preserved (Windows paths) + `\` separator still splits, bare `.`/all-dots skipped to match `codescan_describe`, `if` on numeric scan var works with `tostring` (proven-fail on pre-2.0.8) |
| `test_codescan_v300_critical.do` | v3.0.0 critical and contract regressions, each proven red by mutating the fix out: transactional rollback (C1), empty-match regex rejection (C2), codefile optional-column typing (C3), extended-missing blanking (C4), file-overwrite authorization (C5), `r(sensitivity_n)` (I2), labels reaching console/graph/export while machine names stay put (I1), three-state `unmatched()` (I4), `total_hits` vs `positive_units` (I3), first-slot vs `allslots` detail attribution (I5) |
| `test_codescan_v2_no_scoring.do` | v2.0 contract: `score()`/`hierarchy()` rejected (rc=198), basename codefile gone (rc=601), core scan intact |
| `test_codescan_v203_hardening.do` | v2.0.3: malformed-regex rejection (compile-probe, define()+codefile()+exclusion), unicode `nocase` (å/Å), ASCII regression guard, `r(n_excluded_missingdate)` |
| `test_codescan_v410.do` | v4.1.0, 10 of 12 proven red on 4.0.1: `codescan_describe` reproducibility across repeated runs (top codes, the reported code SET at a tie-straddled `top()` cutoff, chapters, and the `save()` draft codefile), `r(detail_allslots)` vs the rule that actually built `r(varcounts)` under `countmode`, the `lookforward(-1)` / `level(0)` numeric-option sentinels, dead dotted prefix under `nodots`, `matched_code()` truncation, repeated `lookback()` window |
| `test_codescan_v415.do` | v4.1.5: Unicode `level()` prefix truncation (`usubstr` vs `substr`), `export()` pattern/exclusion `str244` width, `codescan_describe` early `save()` extension validation, `graph` bar label `format()` passthrough, `error 2000` without duplicate message |
| `test_codescan_v421.do` | v4.2.1, 8 of 18 proven red on 4.2.0: a zero-width regex keyed to a non-ASCII character rejected on the live scan axis as an inclusion and as an exclusion (with consuming non-ASCII patterns and the ASCII option-time guard as controls), casefold-equivalent `codefile()` columns refused for required and optional fields (each paired with the same call succeeding once the duplicate is dropped), and `save()` writing no codefile after an empty sample or a failing `export()` while a successful call still writes and round-trips it. The zero-width guard is the first error codescan can raise during the scan rather than while parsing options, so two blocks cover the rollback from that new failure site: an in-place `replace` over a caller variable and a `collapse` that must not consume the data |
| `test_codescan_v422.do` | v4.2.2, 6 of 13 proven red on 4.2.1: `frame()` naming the current frame refused at option validation instead of failing at commit with `r(119)` (paired with `frame(default)` from another frame, which is legal and must stay legal); an output name differing from a scanned variable or from `id()` only by case refused (paired with a distinct name that still runs); a `codefile()` value carrying a backquote or `"` followed by `'` refused with the column and row named, where the corrupted expansion used to die at `r(199)` against an unrelated line (paired with a lone double quote, which round-trips and still scans); and the two shipped-doc fixes checked on the shipped files -- the `.sthlp` examples that write `dm_rules.csv` and `codescan_results.xlsx` carrying `replace`, and `r(chapter_#)` appearing as a row of the README stored-results table rather than only in a changelog bullet. Three further blocks are contract pins that pass on 4.2.1 too: the output frame carrying no internal tempvars, and a >80-character label and >244-character pattern/exclusion reaching `export()` and a replayable `save()` codefile whole (the audit's truncation finding, refuted -- `replace` widens a string variable to fit) |
| `test_codescan_v424.do` | v4.2.4, 10 of 13 proven red on 4.2.3: `tostring` writes numeric codes exactly in `codescan` and `codescan_describe` (a 13-digit double code matching its own digits instead of `1.23457e+12`; float `401.9`/`250.01` reading back as typed; 400 random codes round-tripping text → number → scanned text against the generating text as oracle); a `%tm` date and a left-aligned `%-tc` datetime refused under `lookback()`, and every other non-daily unit (`%tw`/`%tq`/`%th`/`%ty`/`%tb`, `%-` forms) refused on either `date()` or `refdate()` while `%-td` still runs; `export(.csv)` writing the prevalence with an explicit `format()` and at full precision without it; and `merge` keeping `: sortedby` (truncated at a sort key the call replaced). Three blocks are contract pins that pass on 4.2.3 too: extended missing never matching under `nocase nodots`, an unwindowed `%tm` date still summarized in its own unit, and session hygiene |
| `test_codescan_v430.do` | v4.3.0, 15 of 20 proven red on 4.2.5: a one-observation dataset with an empty or `.` cell scanning instead of dying at Mata `r(3301)` (regex and prefix); row-level indicators missing on rows outside the window or `if`/`in`, with `summarize`, `count if !missing()`, `unmatched()` and `r(N)` agreeing (binary and `countmode`); `nodots` refusing a regex `\.` or `[.]` in an inclusion or exclusion; `codescan_describe` returning a Latin-1 code and chapter byte for byte and drafting a regex-escaped `.` chapter that matches only its own rows; `export()`/`save()` aliased through a symlink refused up front for new and for existing (`replace`) targets; `save()` writing the `match` column and `codefile()` refusing a call with different matching options, and malformed `match` values; the sensitivity table honouring `format()`. Five blocks are contract pins that pass on 4.2.5 too: collapse/merge person-level values unchanged, the regex any-character `.` still accepted under `nodots`, distinct targets in one directory, a codefile without `match` in any mode, and session hygiene |
| `test_codescan_v431.do` | v4.3.1 regression tests: `codescan_describe` returns all seven distinct codes byte for byte; a regex pattern or exclusion keeps its outer spaces and matches them literally, with a note in the log for an edge space (`define()` and `codefile()`); a prefix pattern still trims its outer spaces; an internal space is kept; an all-space pattern is accepted with the note; a regex with optional leading spaces (`" *I21"`) gets no note; the regex backreference matches (nocase folds case) and the empty-match guards still refuse; a failed `export()` rolls back the indicator, the collapse under `preserve`, and the dataset, with a valid-export positive control; blank trailing `codefile()` rows are ignored and a row with an empty name is refused; `|` and `~` without spaces parse like the spaced forms and a quoted `|` stays alternation; `saving()` refuses a `.csv`/`.tsv`/`.txt`/`.xlsx`/`.xls` extension and writes nothing, and accepts a tempfile, a hex-extension tempfile-style name, a `.v2` name, and an upper-case `.DTA` name; the describe draft carries a `match` column and round-trips through `codefile()` for regex-escaped and letter-only chapters; `codescan_describe` with one code works and a `save()` to a missing directory fails with `r(603)` before any `r()` is posted |
| `test_codescan_v432.do` | v4.3.2, 4 of 4 proven red on 4.3.1: compound-quoted `label()` text carrying a backtick and a `$` reaches the variable label, the date-summary labels, the console table and the export `label` column byte for byte (4.3.1 died at `r(199)`/`r(132)`); the same text round-trips through `save()` and `codefile()` while the pattern column and a `"'` label still refuse; a backslash separates entries only outside quotes; the double-quote, missing-text, invalid-name and unknown-condition refusals are `r(198)` (the embedded-quote one used to die at `r(132)`) |
| `test_codescan_v434.do` | v4.3.4: several empty conditions print one summary note listing every empty name (4.3.3 printed one note per condition); one empty condition keeps the singular note; none prints no note |
| `test_codescan_v101.do` | v1.0.1: path-validation `$`/backtick macro-expansion guard across all five file-path options; strict numeric `format()` validation; multi-window `lookback()` + `replace` with `if` referencing a replaced variable; `codescan_describe, save()` round-trip on mixed-case, backtick, and control-character chapters; `_codescan_codefile` tab trimming; `nodots` regex literal-dot analyzer (optional/alternation accepted, required rejected); `_codescan_validate_regex` POSIX/leading-`]` bracket tracking; `_codescan_engine.ado` reload safety |
| `test_codescan_display_labels.do` | v4.3.3, 6 of 6 proven red on 4.3.2: SMCL markup in `label()` text prints as typed in the console table, the `detail` table and the `graph` bar labels (4.3.2 rendered `{bf:Bold}` as bold "Bold"); the 21-column console cut counts visible characters, not markup; `_codescan_smcl_literal` escapes every brace in one pass and its output renders back to the input; help Example 4 glosses `E116` with the `icd10` description of E11.6, and the `label()` entry shows the compound-quoted macro form; a session holding the older Mata library reloads the escape helper |
| `test_codescan_perf_equiv.do` | v2.0.4: distinct-value memoization equivalence vs brute-force reference + row-order determinism |
| `test_codescan_oracle.do` | Seeded randomized rowwise prefix-count parity against a direct `substr()` oracle, including preservation of a helper-like source variable |
| `test_codescan_adversarial.do` | Hostile inputs: wide varlists, metachars, dup IDs/dates |
| `test_codescan_describe_adversarial.do` | `codescan_describe` hostile inputs, including the empty-inventory save and session-state paths |
| `test_codescan_stress_adversarial.do` | Scale/sparsity/name-collision stress |
| `test_codescan_hostile.do` | Output/helper-pattern name collisions, empty and malformed definitions, repeated replacement, and source-value preservation |
| `test_codescan_axes.do` | qa-lib axis probes (vendored `_qa_state`, `_qa_lifecycle`, `_qa_parity`, `_qa_hostile`): `codescan_describe` caller-state fingerprint on success and on `r(198)`; `codescan` and `codescan_describe` file outputs reproduced across foreign fit A → B → restore A, with a `replace` rewrite leaving no stale rows; windowed `codescan` prevalence equal in `r()`, console, CSV and workbook with an id dropped from the denominator; `codescan_describe` percent equal in `r()` and console; the `label()` hostile-string corpus; codes above `c(maxlong)` and a prefix pair through `tostring` in both commands |
| `test_codescan_install_docs.do` | `net install` smoke + help/README example reality |
| `test_documentation_examples.do` | Every documented example runs as shown, asserted against hand-computed expectations: README Quick Start, row-level indicators, regex/varlist, collapse+window, prefix, export+saving, exclusion, `frame()`, `merge`, multi-window (+`r(sensitivity_n)`), `save()`→`codefile()` reuse, hits-vs-cases + `allslots` attribution, `label()` reaching output while machine names stay put, and the `codescan_describe` `top()`, `save()`, `nodots`, `if`, and `tostring` examples |
| `test_release_integrity.do` | Version sync, `.pkg`/`stata.toc` surface, no dev paths/debris, self-contained SMCL rendering with a positive control |
| `test_fixture_names.do` | Long-name invariance for actual public output values and returned identities. |
| `test_fixture_files.do` | Native-created, absent and opaque filename globals on row/collapse/merge success and refusal, with next native use controls. |

### Validation

| File | Covers |
|---|---|
| `validation_codescan.do` | Core hand-computed matching, prefix, window, collapse, date-summary, and option oracles for `codescan` |
| `validation_codescan_extended.do` | Extended exclusion, output, co-occurrence, merge, sensitivity, frame, export, and invariant oracles split from the former validation monolith |
| `validation_codescan_known_answers.do` | Known-answer matrix across option combinations |
| `validation_codescan_public_known_answers.do` | Pinned counts, death totals, sex-stratified collapse results, wide-slot totals, inventory returns, and Quan et al. boundary cases using the public Australian mortality fixture |
| `validation_codescan_dgp_recovery.do` | DGP known-answer recovery (batch 1): simulated wide-format code data with an independent (ustrregexm/substr/date-arithmetic) oracle across matching, windows, counting, collapse/merge, cooccurrence, sensitivity, and describe |
| `validation_codescan_dgp_recovery2.do` | DGP known-answer recovery (batch 2): the option/output paths batch 1 omitted — matched_code first-hit, unmatched flag, regex/prefix alternation in one condition, multi-pattern & prefix exclusion, multi-window lookback + fixed lookforward, merge-broadcast date/count summaries, countrows+collapse, countmode+merge, patient-level cooccurrence, tostring numeric codes, label() variable labels, detail varcounts first-slot attribution, combined multi-output collapse, alldates shorthand, and empty-window boundary contract |
| `validation_mata.do` | Known-answer equivalence for the Mata fast paths |
| `validation_codescan_io.do` | Save/export/saving artifact fidelity |
| `validation_codescan_output.do` | Graph/co-occurrence output structure, failed-export cleanup, and `format()` propagation to XLSX cell formats. The XLSX checker derives its column letters from the expected header list, so a new export column moves every downstream cell check with it |
| `validation_codescan_describe.do` | `codescan_describe` oracles |
| `validation_codescan_describe_adversarial.do` | `codescan_describe` adversarial oracles |
| `validation_codescan_crosscheck.do` | `codescan` vs hand-computed `regexm()`/manual collapse |
| `validation_countrows.do` | `countrows` oracles |
| `validation_fixture_windows.do` | Every person flag under inclusive zero/three-day lookback/lookforward windows. |
| `validation_fixture_contract.do` | Independent literal code predicates for regex/prefix row, collapse, merge, frame and count outputs across named WIDE variants; exact raw-frequency describe identities. |

### Cross-validation

| File | Covers |
|---|---|
| `crossval_codescan_icd10.do` | Row-level parity with Stata's official `icd10 generate` on the public Australian mortality example, including Quan et al. definitions, dotted codes, wide slots, and exclusion boundaries |

### Support

| File | Covers |
|---|---|
| `_codescan_qa_common.do` | Sandboxed-install bootstrap |
| `run_all.do` | Curated lane runner |
| `CROSSVAL_MODULE_MAP.md` | Source provenance, exact-parity contract, mapping from external comparisons to pinned known answers, and revision triggers |
| `benchmark_codescan_scale.do` | Exploratory wall-time timing at 100k and 1M rows, prefix vs ICU regex; not in any lane |
| `benchmark_codescan_vs_manual.do` | Exploratory head-to-head vs a hand-coded `gen`/`replace` + `regexm()` loop for the same task; asserts identical columns, reports the time ratio; not in any lane |
| `tools/check_codescan_artifacts.py` | Package-local `xlsx` and `svg` artifact checker (openpyxl) |
| `_qa_fx_a5.do` | Byte-identical vendored qa-lib helper; never edited here. |
| `_qa_hostile.do` | Byte-identical vendored qa-lib helper; never edited here. |
| `_qa_lifecycle.do` | Byte-identical vendored qa-lib helper; never edited here. |
| `_qa_metamorphic.do` | Byte-identical vendored qa-lib helper; never edited here. |
| `_qa_parity.do` | Byte-identical vendored qa-lib helper; never edited here. |
| `_qa_state.do` | Byte-identical vendored qa-lib helper; never edited here. |

Neither benchmark is a gate: both are **exploratory** and have no reproducible wall-time threshold, because timings are machine- and load-dependent. They print timings for a human to read; nothing fails on a slow run. Run them by hand:

```bash
stata-mp -b do benchmark_codescan_scale.do
stata-mp -b do benchmark_codescan_vs_manual.do
```

Performance *correctness* is gated instead by `test_codescan_perf_equiv.do`, which is in every lane and asserts the memoized fast path returns exactly what the brute-force reference returns.

`crossval_codescan_icd10.do` uses Stata's official ICD-10 classifier as an independent implementation. It compares every source row rather than only aggregate totals; the companion known-answer suite pins the independently resolved aggregates so a shared runtime or source-data change cannot pass silently.

## Coverage map

| Command | Functional | Validation | Cross-val |
|---|---|---|---|
| `codescan` | Command, option, error, adversarial, regression and fixture names/files suites | Matching/count/window/output/DGP and canonical contract/window oracles | `crossval_codescan_icd10.do` (official ICD-10 rowwise parity) |
| `codescan_describe` | Describe adversarial, command and fixture name/contract suites | Exact describe inventory and raw-frequency oracles | — |

## Lane membership

`quick` ⊆ `core` ⊆ `full`; full is the default release gate. run_all.do owns the exact suite list.

| Lane | Suites |
|---|---|
| `quick` | Functional/regression and core matching/count validations. |
| `core` | Quick plus deterministic known-answer, DGP, I/O, adversarial and canonical fixture contracts. |
| `full` | Core plus official ICD-10 parity, installed documentation and release integrity. |
| `crossval` | Official ICD-10 parity alone. |

Benchmarks are exploratory, run by hand, and excluded from correctness lanes.

## Evidence layers

| Route | Recovery | Reference parity | Published reproduction | Inference calibration |
|---|---|---|---|---|
| `codescan` row-level regex/prefix matching | `validation_codescan_dgp_recovery.do`; `validation_codescan_dgp_recovery2.do` | `crossval_codescan_icd10.do` | `validation_codescan_public_known_answers.do#K2` | none: no inference reported (codescan returns 0/1 indicators, counts, and dates from pattern matching; it computes no standard error, interval, or p-value) |
| `codescan` patient-level collapse/merge with windows | `validation_codescan_dgp_recovery.do` | none: deterministic transform (per-id maximum of the row indicators, or sum under `countmode`, earliest and latest matched date, and distinct-date and row counts over rows inside the `refdate` window; checked by hand-built answers in the Recovery suite) | none: paper publishes no worked example (Quan et al. 2005 tabulates ICD-10 code lists only; it gives no patient-level windowed collapse with expected values) | none: no inference reported (codescan returns 0/1 indicators, counts, and dates from pattern matching; it computes no standard error, interval, or p-value) |
| `codescan_describe` code inventory | `validation_codescan_describe.do` | none: deterministic transform (frequency tabulation of distinct code strings and of their first characters across the scanned variables) | none: no grounding paper (exploratory inventory with no published estimand) | none: no inference reported (`codescan_describe` returns entry counts, unique-code counts, and frequency matrices with no standard error, interval, or p-value) |

## Known gaps

Code values in the data are matched as stored in both modes: leading or trailing whitespace in a data value is not trimmed (prefix-mode patterns are trimmed; data values are not), and the canonical fixture-contract code regex explicitly admits leading spaces. These distinct predicates are checked separately rather than equated with normalized clinical codes.

## Adversarial coverage notes

The adversarial and stress suites concentrate on wide varlists, sparse strings, punctuation and regex metacharacters, case variation, missing IDs and dates, duplicate IDs, numeric `tostring`, output-name collisions, invalid option combinations, repeated calls in one session, installation behaviour, documentation examples, and release metadata. `run_all.do` restores `c(pwd)` to the QA directory after each suite so an install-smoke test cannot poison downstream path derivation.

qa-lib axis cells (`check qa codescan --view axes`) are probed in `test_codescan_axes.do`, plus the existing `codescan` fingerprints in `test_fixture_files.do` and the `codescan_describe` fingerprint in `validation_fixture_contract.do`. Receipt: fingerprint 2/2, fingerprint-error 2/2, lifecycle 2/2, parity 2/2, hostile-strings 1/1, hostile-fixture 2/2. `codescan` is rclass and reads no `e()`, so its lifecycle cells run it as the postestimation step across foreign `regress` fits and compare its file outputs (CSV checksum, `.dta` datasignature) after restore. The hostile-strings corpus goes through `label()`; the two corpus strings containing a double quote are refused with `r(198)` by contract.
