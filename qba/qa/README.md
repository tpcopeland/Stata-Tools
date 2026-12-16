# qba QA

The `qba` QA suite is flat and concern-oriented, with one curated lane runner and independently runnable suites at the `qa/` root.

## How to run

For a faster full run on Linux, run `python3 tools/run_full.py` from `qba/qa`. It runs two private copies of one snapshot with one Stata processor each. One worker runs the cross-validation suites and documentation examples. The other runs the remaining core checks. It checks every suite against the file inventory, reports both timings and keeps the scratch logs on failure. The launcher needs Python 3, `stata-mp` and the dependencies below. Run `python3 -B tools/test_run_full.py` to test its log checks.

The launcher uses two lock files under `/run/user/$UID/stata-slots` when available and `/tmp/qba-qa-$UID/stata-slots` otherwise. Set `QBA_STATA_SLOT_DIR` to share a different lock directory with concurrent Stata jobs using `slot0.lock` and `slot1.lock`.

For one Stata process, use these commands from a scratch copy of the repository.

```bash
cd qba/qa
stata-mp -b do run_all.do             # full lane (default release gate)
stata-mp -b do run_all.do quick       # fast functional and contract lane
stata-mp -b do test_qba_v113.do       # one suite, standalone
```

Run `full` once for the entire suite. It runs each check once, including all of `quick`, `core` and `crossval`. Use the smaller lanes on their own for focused work. The runner verifies a single matching `RESULT:` line with positive, reconciled counts for each successful suite. Both `full` and `crossval` fail on a dependency skip.

## Isolation

Run lanes from a scratch copy that preserves `scratch/{_data,tabtools,qba}` and remove copied `qa/*.log` and `qa/run_all_status.txt` before starting. `run_all.do` writes into the active `qa/` directory, so concurrent runs there can silently overwrite logs; the tell is `run_all.log` disagreeing with a suite's own log.

| Sibling | Required by | Behavior if absent |
|---|---|---|
| `_data` | Scratch-layout and documentation checks | Hard failure |
| `tabtools` | Install/documentation smoke paths | Hard failure |

## Conventions

- `test_*` files cover functional, regression, contract, release, and adversarial behavior; `validation_*` files use known-answer or invariant oracles; `crossval_*` files compare with independently implemented Python/R or published-code oracles.
- Every maintained suite should end with `RESULT: <name> tests=N pass=N fail=N [skip=N]` and exit nonzero on failure. The `full` and `crossval` lanes treat any skip as a failure.
- The lane isolates `PLUS` and `PERSONAL` and restores the search path after each suite. Individual suites use either the local source tree or a local installation. Use a disposable Stata session for standalone runs. Install-based suites use temporary `PLUS` and `PERSONAL` directories, restore both directories, and set the session’s `net set ado` destination to `PLUS`.
- Paths derive from `c(pwd)`; no suite depends on a machine-local repository path.
- Test data are generated at runtime from inline tables, Stata example data, or seeded draws; no generated dataset is a tracked oracle.
- Generated `.log`, `.smcl`, `.dta`, `.xlsx`, and graph files are disposable and gitignored; only package `demo/` assets may be tracked generated files.

## Dependencies

| Suite or lane | Needs | If missing |
|---|---|---|
| `crossval_python_qba.do` | Python 3 used by Stata | Hard failure |
| `crossval_external_qba.do` | `Rscript` and R package `episensr` | Suite reports skip; `full`/`crossval` fail |
| `crossval_episensr_dta.do` | `Rscript` and R packages `haven` and `episensr` | Hard failure |
| `crossval_fml_totalerror.do` | `Rscript` with base R | Hard failure |

A missing dependency is installed and the affected lane rerun; it is not replaced with an internal-sanity check.

## File index

### Functional and regression tests

| File | Covers |
|---|---|
| `test_qba.do` | Core behavior, options, error paths, returns, and state preservation across the public commands |
| `test_qba_multi_review.do` | Exact and adjacent inverse boundaries, identity corrections, extreme table scales and distribution quantiles, parser errors and the 20% warning on all four simulation paths |
| `test_qba_sessions.do` | Caller state on failure, restored model estimates, file contents and literal filenames, and plotted values against returned results |
| `test_qba_plot_review.do` | Grid endpoints, zero cells, extreme ratios, graph names, reference lines and export paths |
| `test_qba_confound_review.do` | Ratio and E-value extremes, convergence, confidence limits, mixed models and effect-scale declarations |
| `test_qba_tables_review.do` | Exact inverse counts, sampling fractions, total-error draws at distribution limits and state after rejected requests |
| `test_qba_errors.do` | Exact invalid-cell error code, legal inverse input, and caller-data preservation for `qba_misclass` |
| `test_qba_v110.do` | Regression locks for coefficient selection, model integration, saving, and graph behavior |
| `test_qba_v111.do` | Regression locks for HR/IRR, level defaults, and `cloglog` scale handling |
| `test_qba_v112.do` | Regression locks for missing inputs, save failures, model-scale rejection, option coverage, and release install behavior |
| `test_qba_v113.do` | Regression locks for estimator-scale handling, total-error validity masks, method labels, and second-edition citations |
| `test_qba_v120.do` | Plot legibility regressions asserted on exported SVG: distribution median green and solid null line, labelled tornado reference lines, outline-free tipping tiles. |
| `test_qba_v123.do` | Exact zero cells after sampling or selection fractions, fractional counts and interpolated plot rates; failed fits reported through `e(rc)`; notes for a `measure()` label that contradicts the model |
| `test_qba_review_regressions.do` | v1.2.1 regressions for the 2026-11 external review: explicit -999/-1 values validated rather than read as omitted, seed() domain, `from_model` t-based CI against `r(table)`, linear `measure()`, ratio-contract CI domain, `totalerror` reclass masking, user-scale `r(dist_se)`, compound-quoted `saving()`, selection zero cells, off-route `qba_plot` options, tipping with an undefined observed measure, tornado label placement, missing-draw flagging |
| `test_qba_fml2023.do` | Method-alignment contracts from Fox, MacLehose, and Lash plus E-value scale conversions |
| `test_qba_contract_detect.do` | Consumption of active `tmle`/`ltmle` estimator contracts |
| `test_qba_docs.do` | Installed examples, documentation tokens, and the self-contained SMCL render oracle with positive control |
| `test_qba_documentation_examples.do` | Literal examples from every shipped qba help file, including Monte-Carlo and optional tmle workflows |
| `test_qba_plot_release_deep.do` | Installed surface, metadata/date agreement, package manifest, examples, and graph failure returns |
| `test_qba_hostile.do` | Deterministic hostile parser and state contracts: invalid 2x2 cells return the documented error and preserve hostile user names and data |
| `test_qba_qa_common_bootstrap.do` | QA root discovery and isolated install/restore behavior |
| `test_qba_qa_assert_helpers.do` | Numeric assertion helpers, including missing-value comparison |
| `test_qba_qa_text_assertions.do` | File-content assertion helpers and their failure cases |
| `test_qba_qa_manifest_sync.do` | Runner membership and shipped-file manifest completeness |
| `test_refactor_distribution_loader_install.do` | Distribution-helper resolution after install |
| `test_refactor_distribution_autoload.do` | Distribution-helper autoload, partial bundles and stale helpers with plausible output |
| `test_refactor_distribution_parser_contracts.do` | Distribution parser accept/reject contracts |
| `test_refactor_mc_return_contracts.do` | Probabilistic return surfaces across analysis commands |
| `test_refactor_mc_known_answer.do` | Constant-distribution Monte Carlo results against analytic answers |
| `test_refactor_rng_contracts.do` | Seed reproducibility and different-seed behavior |
| `test_refactor_saving_parser_adversarial.do` | `saving()` parsing with replacement and hostile filenames |
| `test_refactor_save_failure_contracts.do` | Analytical returns after a failed save |
| `test_refactor_saved_schema.do` | Saved Monte Carlo dataset schemas |
| `test_refactor_qba_plot_cell_contracts.do` | Plot cell-validator accept/reject contracts |
| `test_refactor_qba_plot_contracts.do` | One isolated installation covers helper resolution, metadata for all three plot types, parser and export failure checks |
| `test_qba_adversarial_misclass.do` | Misclassification negative paths and helper failures |
| `test_qba_adversarial_misclass_deep.do` | Deeper parser, schema, and state-preservation attacks for misclassification |
| `test_qba_adversarial_selection_confound.do` | Selection and confounding negative paths plus real model families |
| `test_qba_adversarial_selection_deep.do` | Deeper selection parameter, save, and state attacks |
| `test_qba_adversarial_confound_deep.do` | Deeper coefficient eligibility, estimator-family, Monte Carlo, and state attacks |
| `test_qba_adversarial_multi_plot.do` | Multi-bias and plot negative paths |
| `test_qba_adversarial_multi_deep.do` | Deeper multi-bias option, ordering, and saved-schema attacks |

### Validation

| File | Covers |
|---|---|
| `validation_qba.do` | Broad analytical and distribution-helper known answers |
| `validation_qba_boundaries.do` | Boundary values and multi-bias invariants |
| `validation_qba_precision.do` | Exact-rational tiny and near-null OR/RR effects, corrected cells, scale invariance and 100 identical saved draws across four analytic routes |
| `validation_qba_known_misclass.do` | Hand-computed misclassification oracles |
| `validation_qba_known_selection.do` | Hand-computed selection-bias oracles |
| `validation_qba_known_confound.do` | Hand-computed confounding and `from_model` oracles |
| `validation_qba_known_multi.do` | Hand-computed multi-bias chain oracles |
| `validation_qba_known_plot.do` | Exact plot-grid and dispatcher oracles |

### Cross-validation

| File | Oracle |
|---|---|
| `crossval_python_qba.do` | Independent Python implementations of the main formulas |
| `crossval_external_qba.do` | R `episensr` worked examples |
| `crossval_episensr_dta.do` | Same-run double `.dta` parity with R `episensr::misclass()` for differential exposure misclassification |
| `crossval_fml_totalerror.do` | Published Fox/MacLehose/Lash R algorithms for systematic and total error |
| `crossval_qba_published_greenland-1996.do` | Greenland (1996) printed worked examples: external adjustment 1.39 (p.1109), corrected cells and OR 9.1 (p.1111), all 16 Table 4 ORs, and the eq. (10) selection-bias factor |
| `crossval_qba_published_fox-maclehose-lash-2023.do` | Fox, MacLehose & Lash (2023) Table 3 summary-level random, systematic and total-error medians and intervals for the Table 2 example (1 million draws) |

### Support

| Path | Contents |
|---|---|
| `tools/run_full.py` and `tools/test_run_full.py` | Parallel full run and regression tests for missing, skipped, duplicate or incomplete reports |
| `run_all.do` | Authoritative explicit lane membership and aggregate result contract |
| `_qba_qa_common.do` | Root discovery, isolated installation, cleanup, metadata parsing, and assertions |
| `_qa_lifecycle.do` and `_qa_parity.do` | Replaying analyses after restoring estimates and checking returned values against graph data |
| `_expected_warnings.txt` | Warnings the suites provoke on purpose, so log review does not report them |
| `_qa_state.do` and `_qa_hostile.do` | Session fingerprints and challenging names, strings and values |
| `_qa_fx_a1.do`, `_qa_fx_a6.do`, `_qa_fx_a7.do` and `_qa_metamorphic.do` | Synthetic data, test files and numerical invariants |
| `tools/oracle_episensr_dta.R` | Differential exposure example with double-precision Stata data exchange |
| `tools/oracle_external_qba.R` | Independent `episensr` oracle driver |
| `tools/oracle_fml_totalerror.R` | Published-code oracle transcribed to base R without package code reuse |

The precision targets are recorded in `tools/qba_precision_oracles.json`, including exact-rational effects. The suite compares analytical returns and every saved draw for continuous cell counts and constant bias distributions.

## Coverage map

| Command | Functional | Validation | Cross-val | Also exercised in |
|---|---|---|---|---|
| `qba` | `test_qba` | `validation_qba_known_plot` | — | release and documentation suites |
| `qba_misclass` | core and adversarial suites | `validation_qba_known_misclass` | `crossval_python_qba`; `crossval_external_qba`; `crossval_episensr_dta`; `crossval_fml_totalerror`; `crossval_qba_published_greenland-1996`; `crossval_qba_published_fox-maclehose-lash-2023` | method-alignment, release, and literal documentation suites |
| `qba_selection` | core and adversarial suites | `validation_qba_known_selection` | `crossval_python_qba`; `crossval_external_qba`; `crossval_qba_published_greenland-1996` | release and literal documentation suites |
| `qba_confound` | core, contract, and adversarial suites | `validation_qba_known_confound` | `crossval_python_qba`; `crossval_external_qba`; `crossval_qba_published_greenland-1996` | method-alignment and literal documentation suites |
| `qba_multi` | core and adversarial suites | `validation_qba_known_multi` | `crossval_python_qba`; `crossval_external_qba` | method-alignment and literal documentation suites |
| `qba_plot` | core, refactor, release, and adversarial suites | `validation_qba_known_plot` | — | render and literal documentation suites |

## Lane membership

`quick` is contained in `core`, and `core` is contained in `full`; `full` is the default release gate. The explicit suite lists in `run_all.do` are authoritative.

| Lane | Suites |
|---|---|
| `quick` | Functional/regression, estimator-contract, QA-harness, and refactor-contract groups |
| `core` | `quick` plus validation, adversarial, documentation, and release groups |
| `crossval` | Independent Python/R, published-code, and published-worked-example oracle group; any skip fails the lane |
| `full` | `core` plus `crossval`; any skip fails the lane |

## Evidence layers

| Route | Recovery | Reference parity | Published reproduction | Inference calibration |
|---|---|---|---|---|
| `qba_misclass` simple matrix correction (Greenland 1996 eq. 5-6) | `validation_qba_precision.do` | `crossval_external_qba.do`; `crossval_episensr_dta.do`; `crossval_python_qba.do` | `crossval_qba_published_greenland-1996.do` | none: no inference reported (simple mode returns corrected cells and a point measure under fixed Se/Sp, with no standard error, interval, or p-value) |
| `qba_misclass` probabilistic systematic-error and total-error simulation intervals | `validation_qba_precision.do` | `crossval_fml_totalerror.do` | `crossval_qba_published_fox-maclehose-lash-2023.do` | none: no inference reported (percentile simulation intervals over bias-parameter draws; the authors define them as simulation intervals, not confidence intervals with a coverage claim) |
| `qba_selection` simple and probabilistic selection-bias factor (Greenland 1996 eq. 10) | `validation_qba_precision.do` | `crossval_external_qba.do`; `crossval_python_qba.do` | `crossval_qba_published_greenland-1996.do` | none: no inference reported (point correction and percentile systematic-error simulation interval only, with no standard error or coverage claim) |
| `qba_confound` ratio bias factor and E-value (Schneeweiss 2006 eq. 1a; VanderWeele and Ding 2017) | `validation_qba_precision.do` | `crossval_external_qba.do`; `crossval_python_qba.do` | `crossval_qba_published_greenland-1996.do` | none: no inference reported (the reported CI is the source model's own interval passed through, and the probabilistic route reports a systematic-error simulation interval) |
| `qba_confound` additive coefficient correction | `validation_qba_known_confound.do` | `crossval_external_qba.do` | none: paper publishes no worked example (Schneeweiss 2006 eq. 1b covers risk differences, while this route extends the additive model to continuous linear coefficients) | none: no inference reported (the source model supplies the original interval) |
| `qba_multi` chained misclassification, selection, and confounding | `validation_qba_precision.do`; `validation_qba_known_multi.do` | `crossval_external_qba.do`; `crossval_python_qba.do` | none: paper publishes no worked example (Greenland 1996 p.1115 discusses ordering of combined corrections without a numeric example) | none: no inference reported (percentile systematic-error simulation interval over bias-parameter draws, with no coverage claim) |

## Known gaps

- Representative real estimators are exercised for `from_model`, but the suite does not fit every recognized panel, mixed, count, and survival family on every Stata edition.
- `qba_confound` linear `from_model` corrections have no published worked example to reproduce; the suite checks hand calculations and an independently adjusted R regression.

## Oracles

The external oracle scripts share neither qba runtime code nor nuisance-parameter helpers with the package. `oracle_fml_totalerror.R` follows the study authors' published summary-level algorithms, with the `dplyr` filter chain expressed in base R.

## Canonical fixture contract

archetypes: A6(qba_misclass qba_selection qba_confound qba_multi qba_plot) A7(qba_plot) A1(qba_confound)
fixture-exempt: qba (catalog dispatcher does not consume analytical data)

`validation_qba_fixture_contract.do` runs in core/full: 17 exact outcome-misclassification OR/RR, selection OR and confounding RR checks, with constant-parameter probabilistic paths and one-bias `qba_multi` paths. The table uses qba cell order E1Y1/E0Y1/E1Y0/E0Y0. Friendly and identity sensitivity/specificity boundary cases assert exact corrected cells/effects; constant draws assert 100 valid replicates and exact mean/interval targets. The following suites extend these cases to exposure classification, ordered corrections, graphics, and file handling.

| File | Coverage | Lanes |
|---|---|---|
| `validation_qba_fixture_plots.do` | Actual native graph serset numeric series for outcome/selection/confounding sensitivity curves, canonical friendly and boundary cells, full caller fingerprints after observed native first-graph initialization | core/full |
| `test_qba_plot_fixture_state.do` | Fresh-session absent, opaque-present and empty graph global, success/tipping/early/late refusals with exact caller-state fingerprint; no native warming | core/full |
| `validation_qba_fixture_routes.do` | 34 exact exposure OR/RR, selection OR/RR, combined outcome-misclassification/selection/confounding in both correction orders, relative-effect endpoint and mean-response from_model checks, full caller fingerprints; documented seeded Monte Carlo allows RNG changes | core/full |
| `validation_qba_fixture_domains.do` | Actual sensitivity/prevalence endpoints, invalid and extended-missing inputs; independently forward-generated classification cells and exact retained graph series with full caller fingerprints. | core/full |
| `validation_qba_fixture_callers.do` | Eight exact scalar-cell curves with full caller fingerprints across arbitrary friendly/one-row/missing/label-gap/case/32-byte/signed-large-code/opaque-string caller datasets; these data serve a preservation role and are not analytical inputs | core/full |
| `validation_qba_fixture_ci_domain.do` | Thirteen actual CI-limit cases: independent numerical inversion of the primary sharp bounding equation, risk/protective/null limits, finite positive range and named missing/negative/no-evalue refusals; full caller fingerprints | core/full |
| `test_qba_plot_fixture_files.do` | Actual Unicode and quote-hostile SVG exports (A7.xlsx suffix adapted to supported.svg), exact retained curve and independently checked rendered spacing/ordinate ratios, extensionless existing-target602 and whole owned tree/caller preservation | core/full |

## Numerical precision suites

The tests compare numerical results with independently derived values.

| File | Scope | Cases | Lanes |
| --- | --- | --- | --- |
| `validation_qba_metamorphic.do` | Deterministic OR/RR and constant-draw relations, table-count scaling with correct SE changes; finite returned scalars. | 10 | core/full |
