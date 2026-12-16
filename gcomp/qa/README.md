# gcomp QA

archetypes: A1(gcomp) A3(gcomp) A6(gcomptab) A7(gcomptab)

Canonical fixture adoption is incremental. `validation_fixture_recovery.do` uses A1-SAT to recover the exact standardized risks (49/120 and 11/20) with a saturated outcome model and deterministic `minsim`, and A1-LOGIT for 100,008-subject model recovery, including single-level and near-positivity targets. The transparent eofu adapter duplicates each subject into two visits and observes its unchanged point-treatment outcome only at visit two; it preserves the A1 intervention target. `test_fixture_contract.do` pairs exact SAT baselines with unsorted/sparse/multidigit relabel controls and adds collinear/absent-base nuisance-model controls, and tests native A3 duplicate keys and single-period refusal with successful two-visit limiting-case controls. Refusal checks fingerprint caller data/order, RNG, active estimates, matrices and settings and match the documented cause.

`test_fixture_public.do` adds A6 friendly plus omitted/base/misaligned/factor/long-name/boundary operators with all four formatter sinks, and exact SAT owned-sheet output. `test_fixture_putexcel_context.do` proves configured caller file/sheet continuation and preservation of pending unsaved cells on open-workbook refusal. `test_fixture_model_scale.do` checks native fitted regress default and explicit scales, raw precedence, quoted option bait, and strict both-option/internal/unknown refusals on public and direct helper routes.

`test_fixture_mediation.do` adds a declared no-effect-mediator A1-GAUSS target: TCE/NDE/CDE2 and NIE/PM0. It separates exact fitted CDE transport, known Gaussian coefficient recovery and a conditional Bernoulli mediator Monte Carlo bound, over three MC seeds and friendly/unsorted inputs; all three writer sinks require actual effect labels and numbers.

`test_fixture_mediation_routes.do` adds A1-GAUSS categorical OCE, specific cat3-vs1 and linear-exposure routes over two outcome seeds with friendly/shuffled inputs. It separates exact fitted CDE, known Gaussian contrast sampling and conditional mediator MC checks; normal/percentile/bc intervals are checked as output transport, without interval-calibration claims. `test_fixture_table_refusals.do` exercises genuine OCE table rejection and public/direct early/late errors with empty or literal scalar/macro/matrix caller results, strict state and no new output files.

`test_fixture_session.do` adds A3 duplicate/single-period and A1 late native-draw failures with genuinely empty/full caller estimates and results, cold strict-mode off/on settings and literal payloads; every refused boundary compares full state.

`test_fixture_categorical_support.do` uses A3-TRAJ observed-class count models with supported-class mean controls, then refuses absent literal/arithmetic/qualified/dynamic assignments, unsupported categories produced only by simulated future histories, and factor levels lost from the actual component fit. Both multinomial and ordered-logit routes retain full caller state with empty and opaque result collections. These are marginal category-identity checks, without conditional positivity or interaction-cell support claims.

`test_fixture_category_helpers.do` checks native factor/continuous interactions, base and omitted terms, time-series factors, hexadecimal category identity and random-expression staging with exact state preservation. `test_fixture_native_globals.do` checks absent/empty/literal native reshape and legacy result globals on success and early/after-draw refusals, then executes subsequent native reshape and NB2 commands. `validation_fixture_count_means.do` checks saturated Poisson/NB2 terminal class means against direct observed means, known conditional count laws and shuffled/sparse/multidigit category relations; it uses canonical samples up to the unchanged 10,000-subject cap and makes no causal-recovery or interval-calibration claim.

The declaration retains the complete public scope and leaves unmet cells visible: native multi-period sequential-regime recovery, remaining mediation/link/imputation/resampling routes and remaining model routes, the remaining A1/A3 hostile minima, and remaining gcomptab A6/A7/file-writer cells are not discharged by these suites. Native A3-SEQ risk truth includes period-zero events; gcomp's default longitudinal outcome fit excludes its first visit, so those risk returns are not used as a mismatched oracle.

`run_qa.py` is the canonical fail-closed orchestrator. It runs every Stata suite in a fresh process, resolves the package working tree through `_qa_bootstrap.do`, moves batch logs to a temporary artifact directory, requires an exact terminal `RESULT:` record, and rejects unexplained bootstrap/jackknife `x` or `e` progress markers. `lanes.json` is the machine-readable inventory and budget contract; `feature_matrix.csv` maps every comprehensive-audit requirement to an expected behavior, oracle, and executable gate.

`test_fixture_table_domains.do` checks the public stored-model formatter decimal/font/border/bold thresholds against exact native coefficients and actual XLSX strings/styles. Friendly cells preserve caller state except documented r() publication; eight named hostile option refusals retain full caller state and the existing workbook digest. Academic and none edges are checked exactly.

`test_fixture_intervention_numeric.do` checks nine executable native assignment expressions against independently observed terminal-class Poisson means: nested `cond()`/functions/brackets, ordinary and compound quoted commas, alias-looking quoted text, dollar/backtick literals and a quoted ` if ` with a real qualifier. These are numerical assignment checks, without longitudinal causal or interval-calibration claims. Byte-only `e(interventions)` metadata transport remains deferred under S4.

## Commands

Run from this `qa/` directory:

```bash
python3 run_qa.py --lane quick
python3 run_qa.py --lane core
python3 run_qa.py --lane external
python3 run_qa.py --lane slow
python3 run_qa.py --lane release
python3 run_qa.py --lane full
python3 run_qa.py --lane quick --shuffle --seed 20260713
python3 run_visual.py
```

Golden images are intentionally immutable during ordinary QA. After manually reviewing all three candidate pages, refresh them explicitly with `python3 run_visual.py --update-baseline`; the default command always compares against the committed baseline and fails closed on a page-count change, pixel-audit warning, or visual drift beyond 0.2%.

The compatibility commands `stata-mp -b do run_all.do` and `stata-mp -b do run_refactor_gate.do` delegate to the same orchestrator and emit their own aggregate sentinel. `python3 run_qa.py --self-test-parser` adversarially checks missing-sentinel and resampling-marker detection without starting Stata.

## Lane contracts

| Lane | Budget | Purpose | External dependencies |
| --- | ---: | --- | --- |
| Quick | 60 min | Error paths, audit regressions, parser/failure accounting, refactor guards | Stata; Python standard library |
| Core | 90 min | Main functional, adversarial, interaction, diagnostics, and known-answer validation | Stata |
| External | 120 min | Independent Python/R fixture regeneration and numerical parity | Stata, Python/numpy/pandas/statsmodels, R/mediation |
| Slow | 120 min | Stress, recovery, extended surface, and applied-readiness scenarios | Stata |
| Release | 40 min | Static distribution/docs/XLSX gate, isolated install smoke, printed examples | Stata; Python standard library |
| Full | 430 min | De-duplicated aggregate of quick, core, external, slow, and release | All above |
| Refactor | 40 min | Focused bootstrap/MSM/display/geometry/audit subset | Stata |
| Visual | developer/CI | LibreOffice render, pixel heuristics, and golden-PNG comparison | Stata, LibreOffice, pdftoppm, Pillow, numpy |

Budgets are hard upper bounds; each suite also has the timeout recorded below and in `lanes.json`. The aggregate fails if either bound is exceeded.

## Operational inventory

| Suite | Class | Lane | Timeout | Dependency | Oracle or fixture | Generator / seed | Feature IDs |
| --- | --- | --- | ---: | --- | --- | --- | --- |
| `test_fixture_intervention_numeric.do` | numerical intervention grammar | quick | 300s | Stata | exact observed saturated terminal-class means plus native replacement control and separated class targets | A3-TRAJ; 9281/9282 | nested/quoted/bracket/alias/literal/qualified assignments |
| `test_fixture_public.do` | canonical matrices/files | quick | 300s | Stata/Python/openpyxl | A6 exact coefficient identity and values in display/CSV/Markdown/XLSX; SAT owned-sheet risks | A6/A7; 9141 | raw/eform/omission/stripes/files |
| `test_fixture_putexcel_context.do` | transaction | quick | 300s | Stata/Python/openpyxl | Full context fingerprints plus subsequent caller writes, pending unsaved cells/live handle | A6 | native putexcel context |
| `test_fixture_mediation.do` | canonical mediation recovery/exports | quick | 300s | Stata/Python/openpyxl | Balanced GAUSS target TCE/NDE/CDE2, NIE/PM0; exact fitted CDE, derived mediator MC bounds and real CSV/Markdown/XLSX | 9151; MC9152–9154 | OBE/control/minsim/moreMC and shuffled input |
| `test_fixture_mediation_routes.do` | canonical mediation routes/CI transport | quick | 300s | Stata/Python/openpyxl | OCE/specific/linexp exact fitted CDE; known contrast targets; actual three-sink normal/percentile/bc cells | 9191/9193; MC9192 | categorical, selected contrast, unit shift and shuffled inputs |
| `test_fixture_table_refusals.do` | writer refusal transactions | quick | 300s | Stata/Python | full caller r/e/state and absent output files on real OCE and early/late public/helper refusals | 9191/9192 | empty and opaque result collections; serialization fault |
| `test_fixture_categorical_support.do` | categorical simulation boundaries | quick | 300s | Stata/Python | direct supported-class terminal means and strict named unsupported-category refusals | A3-TRAJ; 9205/9211/9212/9213 | literal/expression/qualified/dynamic/future/fitted-domain loss, empty/full caller results |
| `test_fixture_category_helpers.do` | internal category boundaries | quick | 300s | Stata | native factor/continuous/TS/base/hex support and exact state/RNG staging | A3-TRAJ; 9251/9252 | actual draw rows and marginal fitted-level support |
| `test_fixture_native_globals.do` | native session boundaries | quick | 300s | Stata/Python | exact global presence/bytes plus full refusal state and next native reshape/NB2 | A1-GAUSS/A3; 9191/9192/9195/9231/9232/9233 | cold/empty/opaque, early/after-draw errors |
| `test_fixture_table_domains.do` | stored-model formatter domains | quick | 300s | Stata/Python | exact point strings/fonts/all border edges/significance bold; strict named refusal and workbook digest | A6-ESTMAT | decimal1/6, font1/72, four borders, bold0/.001/.999 and eight invalid values |
| `validation_fixture_count_means.do` | conditional observed-count arithmetic | core | 300s | Stata | direct terminal class means, known Poisson/NB2 law scales and seeded relabel/order relations | A3-TRAJ; 9201/9203/9241 | Poisson/NB2 and mlogit/ologit; unchanged n cap10000 |
| `test_fixture_session.do` | estimation refusal session boundaries | quick | 300s | Stata/Python | exact r/e/RNG/global/data/session preservation, named duplicate/single-period and after-draw fault causes | 9191/9192/9195 | off/on strict mode and genuinely empty/opaque results |
| `test_fixture_model_scale.do` | parser/scale | quick | 300s | Stata/Python | Native regress coefficients; public/direct defaults/eform/noeform/raw and strict conflicts | A1-GAUSS; 9147 | component scales/parser |
| `test_fixture_domains.do` | canonical option domains | quick | 300s | Stata | SAT rational risks; inside/outside domains and complete refusal fingerprints | 9141/9142 | commands/simulations/samples/seed/imp_cycles/modelstyle |
| `test_fixture_contract.do` | canonical F/U | quick | 300s | Stata | SAT exact cells; SEQ structural refusals | 9141, 9145 | key/order/relabel/state |
| `validation_fixture_recovery.do` | known-answer/recovery | core | 300s | Stata | A1-SAT exact and A1-LOGIT enumerated truth | 9141, 9143 | limiting-case causal risks |
| `test_errors.do` | functional | quick | 600s | Stata | explicit return-code matrix | fixed seeds in suite | option error surface |
| `test_audit_remediation.do` | adversarial/known-answer | quick | 2400s | Stata | 24 package-local audit probes | per-probe seeds | C01-C05, C07, C30, H01-H15, GCTAB-H02-H06, M01, M03 |
| `test_expected_resampling_failure.do` | adversarial | quick | 300s | Stata | fail-closed rc plus bounded progress markers | 606 | C06, Q02 |
| `test_gcomptab_regressions.do` | functional | quick | 600s | Stata | mocked result/value and workbook contracts | fixed | gcomptab regressions |
| `test_gcomp_v147.do` | regression | quick | 600s | Stata | stored-result presence, exact t inference, and option-validation contracts | 14701/14702 and fixed small samples | v1.4.7 regressions |
| `test_fit_sample_loss.do` | regression | quick | 600s | Stata | independent native category-loss counts, named prediction refusals and supported warning controls | 424242/424243 | C09 |
| `test_structural_rules.do` | regression/known-answer | quick | 900s | Stata | analytic deterministic-structure effects, complement N, saved-arm simulated-history identity, time-varying dispatch, and exact errors | 424242/51002-51007 | C10 |
| `test_count_commands.do` | regression/known-answer | quick | 900s | Stata | Poisson/NB2 DGP recovery, independent gamma-Poisson standardization, saved count draws, validation, and imputation | 52001-52005 | C11 |
| `test_gcomp_v201_hotpath.do` | regression | quick | 900s | Stata | exact seeded e()/saved-arm identity plus post-death absorption invariant | 202608281-202608283 | v2.0.1 death/visitcalc/monotreat hot paths |
| `test_refactor_bootstrap_dispatch.do` | regression | quick/refactor | 600s | Stata | repeated-seed matrix identity plus all-family helper/support oracle | fixed | GCOMP-R01 bootstrap dispatch |
| `test_refactor_msm_omitted.do` | regression | quick/refactor | 600s | Stata | full matrix stripes and omitted-term absence | fixed | C04 |
| `test_refactor_display_golden.do` | regression | quick/refactor | 600s | Stata | text snapshot predicates | fixed | display contract |
| `test_refactor_gcomptab_geometry.do` | regression | quick/refactor | 600s | Stata | workbook geometry/content | fixed | GCTAB-H01 |
| `test_gcomp.do` | functional | core | 1800s | Stata | command/e()/saved-output assertions | scenario seeds | broad public surface |
| `test_gcomp_hostile.do` | adversarial | core | 300s | Stata | deterministic invalid-input and empty-sample contracts | 303103 | hostile parser/sample paths |
| `test_adversarial_gcomp.do` | adversarial | core | 1200s | Stata | state/error/covariance assertions | scenario seeds | H07, C06 |
| `test_gcomp_validation.do` | functional | core | 600s | Stata | invalid-role/panel/mode matrix | scenario seeds | validation surface |
| `test_gcomp_diagnostics.do` | functional | core | 900s | Stata | diagnostic schema/name checks | 42 | M03 |
| `test_interactions.do` | interaction | core | 1200s | Stata | targeted option-pair/error invariants | scenario seeds | mode interactions |
| `test_gcomp_imputation_mlogit.do` | functional | core | 900s | Stata | multinomial predicted-marginal oracle | fixed | H01, H12 |
| `test_gcomptab_doseresponse.do` | functional | core | 600s | Stata | dose-response values and mode isolation | fixed | table dose mode |
| `test_gcomptab_text_export.do` | functional | core | 600s | Stata | Markdown/CSV content predicates | fixed | GCTAB-H03 |
| `test_theme_removed.do` | regression | core | 300s | Stata | Removed theme() parser rejection | fixed | format API removal |
| `test_gcomp_quiet.do` | regression | core | 600s | Stata | no Mata source echo on first use; no internal notes from `gcomptab` (mediation, dose-response, models) | 12345, 54321 | console hygiene |
| `test_models.do` | functional | core | 600s | Stata | component-model table contracts | fixed | H15, GCTAB-H01 |
| `test_adversarial_gcomptab.do` | adversarial | core | 900s | Stata | path/state/format error matrix | fixed | GCTAB-H02-H06 |
| `validation_adversarial_gcomp.do` | validation | core | 600s | Stata | empty/support/error invariants | fixed | C07, H13 |
| `validation_extra.do` | validation | core | 1200s | Stata | CI/decomposition/stability invariants | 42 | inference surface |
| `validation_gcomp.do` | validation | core | 1800s | Stata | DGP and stored-result known answers | explicit per test | D01, C06 |
| `validation_timevarying.do` | validation | core | 900s | Stata | subject counts and final-row invariance | 20260421 | longitudinal core |
| `crossval_fixture_provenance.do` | provenance | external | 2400s | Python/R | cell-by-cell regenerated-fixture diff | `data/fixture_manifest.json` | Q06 |
| `crossval_daniel2011_published.do` | published cross-validation | external | 1200s | Stata | Daniel et al. (2011) static/dynamic tables on the original public `tvc1` dataset | 79/801; Stata Journal data (`STATA_QA_DATA` or download) | C12 |
| `crossval_gcomp.do` | cross-validation | external | 1200s | Stata + R fixture | analytical truth and R mediation | `generate_r_benchmarks.R`; 42/12345 | mediation triangulation |
| `crossval_external_replication.do` | cross-validation | external | 1200s | Stata + Python fixture | statsmodels plug-in effects | `generate_external_replication.py`; listed seeds | OBE/EOFU point effects |
| `crossval_mediation_se.do` | cross-validation | external | 1800s | Stata + Python fixture | statsmodels bootstrap point/SE/V | `generate_mediation_se_reference.py`; manifest | mediation inference |
| `crossval_timevarying_se.do` | cross-validation | external | 1800s | Stata + Python fixture | subject-bootstrap EOFU point/SE/V | `generate_timevarying_se_reference.py`; manifest | longitudinal inference |
| `crossval_intervention_imputation.do` | cross-validation | external | 1800s | Stata + Python fixture | dynamic/stochastic/imputation point/SE/V | `generate_intervention_imputation_reference.py`; manifest | H11-H12 |
| `crossval_timevarying.do` | cross-validation | external | 900s | Stata + NumPy fixture | forward-MC potential outcomes | `generate_timevarying_reference.py`; 20260421 | longitudinal level/direction |
| `crossval_longitudinal_extended.do` | cross-validation | external | 1800s | Stata + Python fixture | survival/longitudinal point/SE/V | `generate_longitudinal_extended_reference.py`; manifest | extended longitudinal |
| `crossval_mediation_extended.do` | cross-validation | external | 1800s | Stata + Python fixture | OCE/specific/linear point/SE/V | `generate_mediation_extended_reference.py`; manifest | extended mediation |
| `test_stress.do` | stress | slow | 1800s | Stata | finite/ordered/stability assertions | scenario seeds | numerical stress |
| `validation_gcomp_recovery.do` | known-answer | slow | 1800s | Stata | forward-simulation truth | documented seed | longitudinal recovery |
| `validation_gcomp_recovery_extended.do` | known-answer | slow | 2400s | Stata | finite-sample analytical DGP truth | documented seeds | estimand recovery |
| `validation_gcomp_recovery_surface.do` | known-answer | slow | 3600s | Stata | 15 bespoke analytical/forward DGPs | documented seeds | option-surface recovery |
| `validation_daniel2011_regime_rules.do` | known-answer | slow | 1200s | Stata | exact saved histories for persistent versus instantaneous CD4-threshold regimes | 802; Stata Journal data (`STATA_QA_DATA` or download) | C13 |
| `validation_peripartum_readiness.do` | applied validation | slow | 2400s | Stata | study-shaped known-answer DGP | documented seed | applied mediation |
| `test_package_release.do` | release/static | release | 900s | Python stdlib | package/version/SMCL/XLSX semantic contract | shipped demo workbook | D01-D07, GCTAB-H01, Q05, Q08 |
| `test_install_smoke.do` | install smoke | release | 900s | Stata | isolated PLUS/PERSONAL command/helper discovery | fixed | Q03 |
| `test_doc_examples.do` | documentation | release | 1200s | Stata | printed executable examples | documented seeds | D03, D07 |

## External fixture policy

Ordinary cross-validation reads committed fixtures and never runs a generator in place. `crossval_fixture_provenance.do` copies `data/` to a temporary directory, verifies the pinned runtime versions, executes every command in `data/fixture_manifest.json`, and compares headers, row counts, string cells, and numeric cells to the committed files. A drift artifact is reported in the suite log; tracked fixtures are never rewritten. The manifest records method, command, seeds, and the narrow tolerance used only for serialization-level floating-point drift.

The Daniel et al. (2011) suites read the original Stata Journal `st0238/tvc1.dta`, third-party data that is not distributed here (provenance: `data/daniel2011/SOURCE.md`, SHA-256 `14341aa076691bb2ba8b2f36b40543b1edad1a89a6708a46ce6be884fa38c5f5`). `_gcomp_qa_extdata.do` finds it under `STATA_QA_DATA` (a local directory of third-party QA source data laid out `<package>/<set>/<file>`) or downloads it from `https://www.stata-journal.com/software/sj11-4/st0238/tvc1.dta`, and checks its length and `checksum` CRC (r(459) on mismatch, r(601) when neither source is available); the published-example suite additionally checks its subject count, event count, panel key, and visit support before estimation.

## Install and artifact hygiene

All source suites call `_qa_bootstrap.do`, which prepends the package directory, discards cached programs, and asserts the exact resolved paths for `gcomp.ado` and `gcomptab.ado`. Only `test_install_smoke.do` calls `net install`; it first prints `ado dir`, then uses temporary isolated `PLUS` and `PERSONAL` directories and restores them.

The orchestrator deletes any same-named stale batch log before launch and moves the fresh log to the reported `/tmp/gcomp-qa-<lane>-*` directory. Suites put generated workbooks, datasets, and explicit logs under `c(tmpdir)` and remove deliberate scratch outputs. A missing log, stale/missing terminal sentinel, nonzero Stata exit, timeout, budget overrun, or undeclared resampling failure marker fails the lane.

## Visual gate

`test_package_release.do` uses the vendored standard-library `tools/check_xlsx.py` for sheet identity/order, dimensions, content, numeric types, merges, fonts, borders, and content-fitting column widths. `run_visual.py` is developer/CI-only: its package-local LibreOffice/pdftoppm path runs blank/right-edge clipping heuristics and compares against the golden PNGs in `baseline/render/`.

## Static checker regression tests

Run `python3 -m unittest discover -s qa/tools -p test_check_release.py` from the package directory. `tools/test_check_release.py` checks isolated metadata validation, the distribution-date rule (the `.pkg` date may be later than `gcomp.ado` after a documentation-only edit but never earlier, and the README must match it), incorrect repository badges, and the strict missing-README path in temporary package copies.

`tools/check_release.py` always evaluates package contracts. If the repository-root README is absent, it explicitly reports the repository badge check as not applicable. For a full release checkout, run `python3 qa/tools/check_release.py . --require-root-readme` so a missing root README fails the gate; an existing root README is always checked.
