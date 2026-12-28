<p align="center"><img src="../_resources/logos/psdash_hex.svg" width="150" alt="psdash hex logo"></p>

# psdash — Propensity-score diagnostics in one dashboard

**Version 1.9.8** | 2026-12-28

[![version](https://img.shields.io/badge/version-1.9.8-1a5f91?style=flat-square)](#version-history) [![Stata 16+](https://img.shields.io/badge/Stata-16%2B-1a5f91?style=flat-square)](#requirements) [![MIT license](https://img.shields.io/badge/license-MIT-1a5f91?style=flat-square)](../LICENSE) [![Part of Stata-Tools](https://img.shields.io/badge/part%20of-Stata--Tools-0e3a5a?style=flat-square)](../README.md)

**[Quick Start](#quick-start)** · **[Installation](#installation)** · **[Worked Examples](#worked-examples)** · **[Key Options](#key-options)** · **[Stata-Tools](../README.md)** · **[Report a bug](https://github.com/tpcopeland/Stata-Tools/issues)**

`psdash` checks propensity-score overlap, covariate balance, weight stability, and common support, one panel at a time or as a single dashboard with a PASS or FAIL verdict. It reads its inputs from `teffects`, `logit`, `probit`, `mlogit`, or a supported producer contract, or takes a treatment, propensity score, and weights you supply.

## Quick Start

After [installing](#installation), build the demo's confounded statin cohort, fit a propensity-score model, and run all four diagnostics at once:

```stata
clear
set seed 20260226
set obs 800
gen double age = rnormal(55, 12)
label variable age "Age (years)"
gen byte female = runiform() < 0.48
label variable female "Female sex"
gen double bmi = rnormal(27, 5)
label variable bmi "Body mass index"
gen double sbp = rnormal(135, 22)
label variable sbp "Systolic BP (mmHg)"
gen double cholesterol = rnormal(200, 40)
label variable cholesterol "Total cholesterol"
gen double lp = -3.5 + 0.04*age + 0.6*female + 0.03*bmi + 0.008*sbp
gen double ps_true = invlogit(lp)
gen byte statin = runiform() < ps_true
label variable statin "Statin use"
label define yn 0 "No" 1 "Yes"
label values statin yn
drop lp ps_true
gen double ldl_change = -15 - 20*statin + 0.3*age + 5*female + 0.5*bmi + rnormal(0, 10)
label variable ldl_change "LDL change (mg/dL)"
quietly logit statin age female bmi sbp
predict double ps, pr
gen double ipw = cond(statin==1, 1/ps, 1/(1-ps))
psdash combined statin ps, covariates(age female bmi sbp cholesterol) wvar(ipw)
```

<p align="center"><img src="demo/dashboard.png" width="720" alt="Propensity score diagnostics dashboard with four panels: overlapping propensity-score densities for treated and control with common-support bounds, a Love plot where every adjusted standardized mean difference falls inside the shaded 0.1 band, an IPTW weight histogram with a long control-arm tail, and a Diagnostic Summary scorecard with the verdict and one row per panel"></p>

<sub>Drawn by `demo/demo_psdash.do` (section 6), which also sets the `white_tableau` scheme and passes `saving()`. In the console the run ends `Overall: FAIL`: balance is achieved, but three weights exceed the default extreme-weight cutoff of 10.</sub>

## Features

- **One verdict across four diagnostics.** `psdash combined` runs the overlap, balance, weight, and support panels on one complete-case sample and returns `r(verdict)` (PASS or FAIL) with `r(warnings)` naming each finding and an analysis-sample ledger.
- **Reads the model you already fit.** After `teffects ipw`, `ipwra`, or `aipw`, the treatment, covariates, propensity score, estimand (`ate`, `att`, or `atc`), and `e(sample)` are detected; after `logit`, `probit`, or `mlogit` you supply only the predicted scores.
- **Raw and adjusted balance on one scale.** Both SMD columns are standardized by the same unweighted pooled standard deviation (Austin 2009) for every estimand, alongside variance ratios and weighted Kolmogorov-Smirnov statistics; `strategies()` overlays raw, ATE, ATT, and ATC balance in one Love plot.
- **Weights you can inspect and repair.** Effective sample size, coefficient of variation, extreme-weight counts, and the maximum-to-mean ratio, with `trim()`, `truncate()`, and `stabilize` written to a new variable through `generate()`.
- **Binary and multi-group treatments.** Generalized propensity scores through `psvars()`, a full-vector positivity floor (`gpsfloor()`), and Crump et al. (2009) optimal trimming for binary treatments.
- **Fails closed.** Producer contracts from `msm_weight`, `tte_weight`, `iivw_weight`, `tmle`, and `ltmle` are checked by the producer's own validity guard; missing, stale, unsigned, or unsupported state is an error, never a guess.

## Requirements

- Stata 16 or later
- No other package for manual workflows or after `logit`, `probit`, `mlogit`, or supported `teffects` estimators
- Automatic detection after `tmle`, `ltmle`, `msm_weight`, `tte_weight`, or `iivw_weight` requires the corresponding producer package and a verifiable producer contract

## Installation

Install the released package from the public GitHub repository:

```stata
capture ado uninstall psdash
net install psdash, from("https://raw.githubusercontent.com/tpcopeland/Stata-Tools/main/psdash") replace
```

For a local checkout, replace the source with the checkout directory:

```stata
capture ado uninstall psdash
net install psdash, from("/path/to/psdash") replace
```

After installation, see help psdash for the complete command-specific help files.

## Commands

| Command | Purpose |
|---|---|
| `psdash` | Display the package overview and available subcommands. |
| `psdash overlap` | Assess propensity-score overlap and report observations outside the empirical region. |
| `psdash balance` | Report raw and adjusted standardized mean differences, variance ratios, KS statistics, and optional Love/distribution plots. |
| `psdash weights` | Summarize weight distribution, effective sample size, coefficient of variation, and extreme weights, with optional modifications. |
| `psdash support` | Assess common support, threshold or quantile trimming, and Crump optimal trimming for binary treatments. |
| `psdash combined` | Run the available diagnostic panels and return a machine-readable overall verdict. |
| `psdash detect` | Resolve the treatment, propensity scores, covariates, weights, estimand, and producer source without running diagnostic panels. |
| `psdash_overlap` | Public overlap-panel entry point; normally use `psdash overlap`. |
| `psdash_balance` | Public balance-panel entry point; normally use `psdash balance`. |
| `psdash_weights` | Public weight-panel entry point; normally use `psdash weights`. |
| `psdash_support` | Public support-panel entry point; normally use `psdash support`. |
| `psdash_combined` | Public combined-dashboard entry point; normally use `psdash combined`. |
| `psdash_detect` | Public detection entry point; normally use `psdash detect`. |

The six `psdash_*` entry points are the autoloaded public programs behind the dispatcher; use the `psdash <subcommand>` forms in new code.

## How It Works

The command family accepts the general form psdash <subcommand> [treatment] [psvar] [if] [in] [, options]. The positional arguments can be omitted when a supported estimation or dataset contract supplies them; use covariates(), wvar(), and psvars() for explicit inputs. A binary workflow uses one propensity-score variable for the treated probability, while a multi-group workflow supplies one generalized propensity score per observed treatment level through psvars().

### Detection contexts

| Context | What psdash resolves | Typical use |
|---|---|---|
| After teffects ipw, ipwra, or aipw | Treatment, covariates, propensity scores, estimand, weights, and e(sample) | psdash combined or an individual panel |
| After cross-sectional tmle | Treatment, _tmle_ps, covariates, and estimand from the producer contract | psdash combined |
| After ltmle | Period-specific propensity scores, weights, identifiers, and periods | Longitudinal psdash combined diagnostics |
| After msm_weight | Period-specific treatment propensity, the analysis weight msm_fit uses (wvar(_msm_tw_weight) for the treatment-only weight), the risk-set indicator, identifiers, and periods | Longitudinal psdash combined diagnostics |
| After tte_weight, save_ps | Observed treatment, saved switch/treatment propensity and its constant-action marker, IP weight, identifiers, and periods | Longitudinal psdash combined diagnostics |
| After iivw_weight | Treatment propensity, treatment covariates, treatment weight, and iivw component state | Treatment diagnostics and weights, iivwcomponent() |
| After `logit`/`probit` | Treatment, covariates, and `e(sample)` are read from the estimation context; the predicted PS is supplied by the user | `predict ..., pr`, then a panel command |
| After `mlogit` (multi-group) | Treatment, covariates, and `e(sample)` are read from the estimation context; generalized PS variables are supplied through `psvars()` | Multi-group diagnostics |
| Manual input | Explicit treatment and PS, with covariates() and wvar() when needed | Fully controlled diagnostics |

teffects psmatch is rejected because it does not expose the propensity-score prediction required by these diagnostics. Longitudinal integrations run period-by-period rather than pooling observations across periods. Individual pooled panels require explicit variables for longitudinal data.

### Producer-contract verification

Producer-contract integrations call the producing command's validity guard before using detected state and check the stamped contract version against the supported compatibility matrix. Genuine persisted TMLE and LTMLE dataset contracts can be rediscovered after save/reload without active estimation results; ambiguous simultaneous contracts fail rather than being guessed. Missing, stale, unsigned, malformed, future, or otherwise unsupported producer state fails closed with an explicit error. Built-in teffects, logit, probit, and mlogit contexts use their estimation results instead of a producer contract. Supplying treatment and a propensity score explicitly always uses manual mode and does not require a producer contract.

Each panel ends with a descriptive status line (WARNING or IMBALANCED when that panel has a finding), while `r(verdict)` (PASS or FAIL) and `r(warnings)` provide the machine-readable result: any panel finding makes the overall verdict FAIL. Graph series colours follow the active scheme (`scheme()` or `set scheme`), taken in the order p1, p6, p2, p3, ... so the first two series stay distinguishable in sequential schemes.

When a usable propensity score is available, balance and weights can create temporary inverse-probability weights for the requested estimand(); these working variables are not left in the dataset. A supplied wvar() takes precedence where the command allows it. Factor variables and interactions in covariates() or auto-detected model terms are expanded into their design columns before balance is calculated.

## Worked Examples

### 1. Binary manual workflow

This workflow estimates a propensity score, runs each individual panel, and creates an in-support indicator. nograph is optional; it is shown here when the table is the main output.

```stata
sysuse auto, clear
logit foreign mpg weight length
predict double ps, pr
psdash overlap foreign ps, nograph
psdash balance foreign ps, covariates(mpg weight length) loveplot
psdash weights foreign ps
psdash support foreign ps, crump generate(in_support) nograph
```

After logit or probit, the estimation context supplies treatment, covariates, and the estimation sample, so a PS-only call such as psdash overlap ps is also supported. With balance or weights after logit or probit, a single positional variable that is not the fitted treatment and holds non-integer values is read as the propensity score even with wvar(), nowvar/noweights, or matched; otherwise one positional argument with those options is explicit treatment-only mode. Pass both treatment and PS when both are needed.

### 2. Automatic detection after teffects

The treatment, covariates, propensity score, estimand, weights, and estimation sample are read from the supported teffects result.

```stata
webuse cattaneo2, clear
teffects ipw (bweight) (mbsmoke mage prenatal1 mmarried fbaby)
psdash detect
psdash combined
psdash balance, loveplot
```

### 3. Precomputed weights and modified weights

Use wvar() when the analysis already has a weight variable, and use generate() before trimming, truncating, or stabilizing so that the original weights remain available.

```stata
sysuse auto, clear
logit foreign mpg weight length
predict double ps, pr
gen double iptw = cond(foreign == 1, 1/ps, 1/(1-ps))
psdash balance foreign ps, covariates(mpg weight length) wvar(iptw) ks
psdash weights foreign ps, wvar(iptw) detail
psdash weights foreign ps, wvar(iptw) trim(99) generate(iptw_trim) replace
psdash support foreign ps, threshold(0.05) compare nograph
```

### 4. Multi-group treatment with generalized propensity scores

For a treatment with nonnegative integer levels, pass generalized propensity scores in ascending treatment-level order.

```stata
clear
set obs 300
set seed 20260506
gen double age = rnormal(60, 10)
gen byte female = runiform() > .5
gen double bmi = rnormal(27, 4)
gen double eta1 = -0.2 + 0.03*(age-60) + 0.25*female - 0.04*(bmi-27)
gen double eta2 = 0.1 - 0.02*(age-60) + 0.02*(bmi-27)
gen double den = 1 + exp(eta1) + exp(eta2)
gen double p0 = 1/den
gen double p1 = exp(eta1)/den
gen double u = runiform()
gen byte arm = cond(u < p0, 0, cond(u < p0 + p1, 1, 2))

mlogit arm age female bmi
predict double ps0 ps1 ps2, pr
psdash overlap arm, psvars(ps0 ps1 ps2)
psdash balance arm, psvars(ps0 ps1 ps2) covariates(age female bmi) loveplot
psdash weights arm, psvars(ps0 ps1 ps2) detail
psdash support arm, psvars(ps0 ps1 ps2) threshold(0.1) nograph
psdash balance arm, psvars(ps0 ps1 ps2) covariates(age female bmi) reference(1)
```

reference() defaults to the smallest observed treatment level and changes the pairwise balance and group summaries without changing the supplied GPS ordering.

### 5. Detection, verdicts, and publication output

Use dryrun when you want the resolved analysis inputs before running panels, and use report() when a cross-sectional combined workbook is required.

```stata
sysuse auto, clear
logit foreign mpg weight length
predict double ps, pr
psdash combined foreign ps, covariates(mpg weight length) dryrun
return list
psdash combined foreign ps, covariates(mpg weight length) report(psdash_report.xlsx) saving(psdash_dashboard.png)
```

## Demo

Demo output is generated from [demo/demo_psdash.do](demo/demo_psdash.do). Run the script from a repository checkout; its rendering helpers require the repository's tc_schemes and logdoc packages, and it writes generated files under demo/.

### Binary treatment

| Diagnostic | Example asset |
|---|---|
| Propensity-score overlap | ![Propensity-score overlap density by treatment group](demo/overlap_density.png) |
| Overlap histogram | ![Propensity-score overlap histogram by treatment group](demo/overlap_histogram.png) |
| Covariate balance | ![Love plot of raw and adjusted balance](demo/love_plot.png) |
| Weight distribution | ![Distribution of analysis weights](demo/weight_distribution.png) |
| Common support | ![Common-support region](demo/support_region.png) |
| Combined dashboard | ![Binary combined diagnostic dashboard](demo/dashboard.png) |
| Automatic teffects workflow | ![Dashboard after teffects](demo/dashboard_teffects.png) |
| Multi-strategy balance, `strategies(raw ate att)` | ![Love plot overlaying raw, ATE, and ATT balance](demo/strategies_loveplot.png) |
| Distributional balance, `distribution(age bmi sbp)` | ![Raw and weighted covariate densities by treatment group](demo/distribution_balance.png) |

The demo also exercises detect, smdmatrix(), support with compare, the combined verdict, report(), and panel-level Excel export. Console output for each section is kept as Markdown transcripts in demo/, for example the binary balance and weight diagnostics in [demo/console_balance_weights.md](demo/console_balance_weights.md) and the multi-group balance table in [demo/console_mg_balance.md](demo/console_mg_balance.md).

### Multi-group treatment

| Diagnostic | Example asset |
|---|---|
| Generalized propensity-score overlap | ![Multi-group propensity-score overlap density](demo/mg_overlap_density.png) |
| Multi-group balance | ![Multi-group Love plot](demo/mg_love_plot.png) |
| Multi-group combined dashboard | ![Multi-group combined diagnostic dashboard](demo/mg_dashboard.png) |

## Command Reference

### General syntax

```stata
psdash [subcommand] [treatment] [psvar] [if] [in] [, options]
```

With no subcommand, psdash displays an overview. For multi-group treatments, use psvars(varlist) instead of relying on a single positional PS variable. detect accepts the same input context but only resolves and reports it.

### psdash overlap

```stata
psdash overlap [treatment] [psvar] [if] [in] [, covariates(varlist) histogram bins(#) bwidth(#) compact nograph saving(filename) scheme(schemename) graphoptions(string) title(string) name(string) xlsx(filename) sheet(string) gpsfloor(#) estimand(string) psvars(varlist) reference(#)]
```

The default graph is a kernel-density overlap plot; histogram switches to overlapping histograms. Detailed multi-group graphs use a separate data-driven x axis for each GPS component because the components can occupy very different probability ranges. The practical-positivity floor is drawn only when it lies within that component's observed range, avoiding empty axis extensions; three-component graphs use one filled row. compact replaces those detailed panels with one grouped box-plot region containing every GPS component and keeps its treatment-group legend on one row. nograph suppresses the graph, bins(30) is the histogram default, and Stata's default bandwidth is used when bwidth() is omitted.

### psdash balance

```stata
psdash balance [treatment] [psvar] [if] [in] [, covariates(varlist) wvar(varname) matched threshold(#) nowvar noweights xlsx(filename) sheet(string) loveplot nograph varnames strategies(strategylist) distribution(varlist) smdmatrix(name) saving(filename) scheme(schemename) graphoptions(string) format(string) title(string) name(string) ks estimand(string) vrbounds(# #) psvars(varlist) reference(#)]
```

The default SMD threshold is 0.1, variance-ratio bounds are 0.5 2.0, the display format is %6.3f, and the Excel sheet is Balance. balance reports raw balance and, when possible, adjusted balance using automatically generated weights unless nowvar/noweights, matched, or a supplied wvar() changes that behavior. loveplot is required for a Love plot; ks adds KS statistics to the displayed table.

### psdash weights

```stata
psdash weights [treatment] [psvar] [if] [in] [, wvar(varname) trim(#) truncate(#) stabilize generate(name) replace detail graph compact saving(filename) xlabel(numlist) scheme(schemename) graphoptions(string) name(string) xlsx(filename) sheet(string) estimand(string) extreme(# #) psvars(varlist) reference(#) iivwcomponent(string)]
```

No graph is drawn unless graph is specified. compact scales overlaid histograms to within-arm fractions instead of raw frequencies, which is useful in a dashboard or when arm sizes differ. Automatic weight axes use data-driven round tick intervals. When the maximum is more than 1.5 times both p99 and the lower extreme-weight threshold, the graph focuses on the central distribution through a rounded limit based on the larger cutoff and states the omitted count and full maximum in a note; the numerical diagnostics still use every weight. xlabel() requests an explicit full-range axis and disables that automatic display cap. trim(#) uses a percentile from 50 through 99.9, truncate(#) applies a positive fixed cap, and any modification requires generate(name); replace permits overwriting that generated variable. The default absolute extreme cutoffs are 10 20, and the default Excel sheet is Weights.

### psdash support

```stata
psdash support [treatment] [psvar] [if] [in] [, covariates(varlist) crump threshold(#) qtrim(#) gpsfloor(#) generate(name) replace compare compact nograph saving(filename) scheme(schemename) graphoptions(string) title(string) name(string) xlsx(filename) sheet(string) estimand(string) psvars(varlist) reference(#)]
```

The default output includes a graph; nograph suppresses it. Detailed multi-group graphs share the overlap command's component-specific axes, relevant-only floor lines, and filled three-component row. compact replaces the detailed component density panels with one box-plot region of the minimum GPS component by observed arm. For binary treatments, threshold(#) must lie strictly between 0 and 0.5, qtrim(#) must lie strictly between 0 and 50, and crump performs Crump et al. (2009) optimal trimming for binary treatments; use threshold() for multi-group treatments. Crump can return alpha zero only when every assessed score is strictly inside (0,1) and its full-sample inequality holds; exact boundary scores require positive-threshold handling and are excluded, while a sample with no interior score fails the retained-sample guard. For multi-group treatments, gpsfloor(0.01) is the default practical-positivity floor and applies to every GPS component. generate(name) creates an indicator for the retained region, and compare requires a binary trimming operation.

### psdash combined

```stata
psdash combined [treatment] [psvar] [if] [in] [, covariates(varlist) wvar(varname) threshold(#) overlapmax(#) essmin(#) imbalmax(#) nooverlap nobalance noweights nosupport supportgraph dryrun report(filename) saving(filename) scheme(schemename) title(string) estimand(string) psvars(varlist) reference(#) gpsfloor(#)]
```

All four panels are requested by default when their inputs are available; the balance panel is skipped when no covariates are detected. threshold(0.1) controls the balance SMD finding threshold, overlapmax(10) is the default maximum percentage outside binary-treatment common support, essmin(50) is the default minimum overall ESS percentage, and imbalmax(0) is the default tolerated number of SMD-imbalanced covariates. The combined thresholds replace the corresponding panel defaults while independent findings such as exact propensity-score boundaries, variance-ratio imbalance, per-arm ESS collapse, weight dominance, and GPS-floor violations remain active. For multi-group treatments, gpsfloor() drives the positivity verdict and the legacy observed-arm min/max overlap remains descriptive. To keep the dashboard readable, its overlap panel uses grouped box plots of each GPS component and its support panel uses the minimum GPS component by observed arm; the standalone overlap and support commands retain their detailed one-density-panel-per-component graphs. For binary treatments the support analysis still runs and feeds the verdict, but the dashboard's fourth cell is a Diagnostic Summary scorecard (the verdict plus each executed panel's key metric and status) rather than a second density plot; supportgraph restores the support density panel, and with nooverlap the support graph takes the overlap cell. nooverlap, nobalance, noweights, and nosupport suppress panels; dryrun resolves inputs without running panels; and, for cross-sectional runs, report() writes sheets for the panels that run plus Summary to an .xlsx workbook.

### psdash detect

```stata
psdash detect [treatment] [psvar] [if] [in] [, covariates(varlist) wvar(varname) estimand(string) psvars(varlist) reference(#)]
```

detect has no graph or diagnostic panels. It prints and returns the resolved source, treatment, propensity-score variables, covariates, weights, estimand, treatment levels, reference level, and longitudinal metadata when present.

## Key Options

### Shared input and estimand options

| Option | Default and behavior |
|---|---|
| covariates(varlist) | Auto-detected from a supported cross-sectional estimation/producer context when available; supply it for manual or pooled balance diagnostics. Factor notation and interactions are expanded into design columns. |
| wvar(varname) | Use a supplied analysis-weight variable; otherwise a supported producer weight or an automatically generated IPTW weight is used where permitted. |
| estimand(ate\|att\|atc) | ate by default; after teffects, the detected e(stat) is respected unless estimand() is explicit. For multi-group treatments, atc is not uniquely defined; use att with reference() for a named arm. |
| psvars(varlist) | Required for multi-group generalized PS input; give one probability per nonnegative integer treatment level in ascending level order. Binary input may be one treated probability or two ordered probabilities, which are range- and sum-validated. |
| reference(#) | The smallest observed treatment level by default; controls pairwise multi-group balance and group summaries. For a treatment coded 0/1 only `reference(0)` is allowed. |

### Graph and export options

| Option | Default and behavior |
|---|---|
| saving(filename) | Save the graph produced by the command using the filename extension; use Stata's graph save separately for a .gph file. |
| scheme(schemename) | Use the requested graph scheme. |
| graphoptions(string) | Pass additional graph options to the generated graph. |
| title(string) | Replace the command's default graph title. |
| name(string) | Set the graph name. |
| xlsx(filename) | Export a panel summary to an .xlsx workbook. |
| sheet(string) | Excel sheet name; defaults are Overlap, Balance, Weights, or Support by panel. At most 31 bytes, none of `: \ / ? * [ ]` or a double quote, no leading or trailing apostrophe, and not `History`; checked before any computation. |

### Balance options

| Option | Default and behavior |
|---|---|
| threshold(#) | 0.1; the imbalance count includes undefined SMDs and absolute SMDs above this value. |
| vrbounds(# #) | 0.5 2.0; bounds for variance-ratio findings. Two-level covariates are excluded from the VR count. Each arm’s variance depends on its own prevalence. |
| nowvar / noweights | Do not generate or use automatic weights; report raw balance only. |
| wvar(varname) | Use a precomputed weight variable instead of automatic PS-derived weights. |
| matched | Report matched/unweighted balance; mutually exclusive with wvar(). |
| loveplot | Draw a Love plot; off by default. Rows use variable labels (factor levels as label: value label), falling back to names. |
| varnames | Label Love-plot rows and distribution panels with variable names instead of labels. |
| nograph | Suppress every balance graph; loveplot, strategies(), distribution(), and saving() are ignored with a note. |
| strategies(strategylist) | Overlay requested raw/ATE/ATT/ATC SMD strategies in a Love plot; requires a propensity score and a treatment coded 0/1. |
| distribution(varlist) | Draw per-covariate distributional balance plots for the requested variables (treatment coded 0/1 only). The figure is named name_dist, so name() may have at most 27 characters with one variable and 26 with 2 to 9. |
| smdmatrix(name) | Save the raw and adjusted SMD matrix under the requested matrix name and return it in r(smd). |
| ks | Display KS statistics; raw and weighted KS statistics are returned whether or not this display option is used. |
| format(string) | %6.3f for displayed SMD values. |

### Weight options

| Option | Default and behavior |
|---|---|
| trim(#) | No trimming unless requested; percentile range is 50 through 99.9. |
| truncate(#) | No fixed cap unless requested; the cap must be positive. |
| stabilize | Off by default; valid for unstabilized 1/PS-scale weights. A note is printed for user-supplied weights whose scale may already be stabilized. |
| generate(name) | Required whenever trim(), truncate(), or stabilize modifies weights. |
| replace | Allow generate() to replace an existing variable. |
| detail | Display the weight percentile table. |
| graph | Draw the weight histogram; off by default. |
| compact | Scale each arm's histogram to fractions instead of raw frequencies. |
| xlabel(numlist) | Set custom histogram x-axis labels and disable the automatic remote-tail display cap. |
| extreme(# #) | Absolute lower and upper extreme cutoffs; defaults to 10 20. The scale-free maximum-to-mean ratio is also returned. |
| iivwcomponent(treatment\|final\|visit) | Select the treatment, final, or visit component after an iivw_weight contract. |

### Support options

| Option | Default and behavior |
|---|---|
| crump | Use Crump et al. (2009) optimal trimming for binary treatments; use threshold() for multi-group treatments. |
| threshold(#) | No manual trim by default; the value must be strictly between 0 and 0.5 for every treatment type. Binary trimming is two-sided, while multi-group values define a one-sided GPS floor. |
| qtrim(#) | No quantile trim by default; binary-only within-group percentile trim, strictly between 0 and 50. |
| gpsfloor(#) | 0.01 for multi-group overlap/support; units must meet the floor in every GPS component. |
| generate(name) | Create an indicator for the retained support region. |
| replace | Allow generate() to replace an existing variable. |
| compare | Report pre/post trimming changes; requires a binary trimming operation. |
| nograph | Suppress the support graph, which is otherwise drawn by default. |

### Combined options

| Option | Default and behavior |
|---|---|
| nooverlap, nobalance, noweights, nosupport | Do not run the named panel. |
| supportgraph | Binary dashboard only: show the support density panel instead of the Diagnostic Summary scorecard. |
| threshold(#) | 0.1 for the balance panel's SMD findings; it is distinct from support's PS trimming threshold and must be positive even when the balance panel is skipped. |
| overlapmax(#) | 10 percent outside binary-treatment common support tolerated before a finding; multi-group verdicts use gpsfloor(). |
| essmin(#) | 50 percent overall ESS tolerated as the minimum before a finding; other weight findings remain active. |
| imbalmax(#) | 0 SMD-imbalanced covariates tolerated before a finding; variance-ratio findings remain active. |
| dryrun | Resolve and display the analysis inputs without running panels. |
| report(filename) | For cross-sectional combined runs, write a multi-sheet .xlsx workbook with panel and summary sheets. |
| gpsfloor(#) | 0.01 for multi-group overlap/support and forwarded to both panels. |

## Stored Results

Diagnostic panel commands store their principal results in r() and print findings with a status and, when appropriate, a concise action line; detect stores resolution metadata without running panels. The defaults are diagnostic heuristics, not automatic evidence that an analysis is valid.

| Command | Important returned results |
|---|---|
| overlap | r(N), r(overlap_lower), r(overlap_upper), r(n_outside), r(pct_outside), r(auc) for binary treatments, treatment/PS/source metadata, and multi-group r(gps_means). |
| balance | r(max_smd_raw), r(max_smd_adj), r(max_vr_raw), r(max_vr_adj), r(max_ks_raw), r(n_imbalanced), r(threshold), weight/source metadata, and matrices r(balance) and r(smd). |
| weights | r(mean_wt), r(sd_wt), r(cv), r(ess), r(ess_pct), r(n_extreme), r(p1), r(p99), r(max_ratio), modification metadata, and r(iivwcomponent) when applicable. |
| support | r(lower_bound), r(upper_bound), r(n_outside), r(pct_outside), r(trim_lower), r(trim_upper), r(n_trimmed), and r(N_remaining) when trimming is requested; r(crump_alpha) when crump is used; comparison results when requested; and multi-group r(gps_means). |
| combined | r(verdict), r(n_warnings), r(warnings), and source/estimand metadata. Cross-sectional runs additionally return r(n_panels), r(N_requested), r(N_analysis), r(n_common_excluded), r(overlapmax), r(essmin), r(imbalmax), and r(report) when report() is used. |
| detect | r(source), r(treatment), r(psvar), r(covariates), r(wvar), r(estimand), r(n_covariates), r(psvar_auto), r(multigroup), r(longitudinal), r(K), r(levels), and r(reference) when applicable. |

Multi-group runs also return group counts, generalized-positivity diagnostics, and the K-by-K r(gps_means) matrix. Longitudinal combined runs return producer metadata, period and arm sample/ESS summaries, missingness and exclusion counts, and the period matrices r(overlap_by_period) and r(weights_by_period).

For cross-sectional combined runs, combined adds panel returns with return add; shared names inherited from panels reflect the last panel that ran, so run the individual command when a panel-specific return surface is needed. r(balance) has one row per covariate for binary treatments and pairwise blocks for multi-group treatments; r(smd) is the compact SMD matrix intended for downstream reporting.

Example:

```stata
psdash balance foreign ps, covariates(mpg weight length)
return list
matrix list r(balance)
```

## Assumptions and Limits

- A column that conflicts with Stata’s temporary variable names (for example, `__000001_x`) stops diagnostics with error 110. Rename the column before retrying. Names Stata could not reach in one call, such as `__MYFLAG1`, are accepted. Both `support` and `weights` reject `generate(_all)` and output names with reserved temporary prefixes.
- Supply distinct variables for the score components in `psvars()`. The observed treatment levels must match the fitted model. Detection and `combined, dryrun` check score ranges and supplied weights in the diagnostic sample.
- A failed combined run restores an existing report or removes a new partial workbook. Only a successful run returns `r(report)`.

- A diagnostic PASS means the configured observed-data thresholds were not crossed; it is not a causal proof and does not establish exchangeability, correct model specification, or adequate study design.
- Binary workflows require two observed treatment groups. Multi-group treatment values must be nonnegative integers, with at most 100 groups, and psvars() must contain one generalized propensity score per level in ascending order; invalid ranges, sums, or missing levels fail rather than being guessed.
- Exact propensity-score boundaries can make generated inverse-probability weights undefined. psdash rejects undefined generated weights instead of silently dropping them; inspect the model, support, and requested estimand before proceeding.
- balance uses available complete cases separately by covariate, so a missing covariate can have a smaller effective sample and is reported in the returned missingness fields. Cross-sectional combined runs instead use one complete-case sample across the requested treatment, PS, covariates, and weight inputs and return its exclusion ledger; longitudinal combined runs use period-specific diagnostics.
- For binary covariates, the variance ratio is not counted as a separate imbalance finding. Adjusted SMDs use a common unweighted pooled-SD scale, while adjusted continuous variance ratios use a scale-invariant unbiased weighted variance; multiplying all weights by a constant does not change these adjusted diagnostics.
- crump is binary-only. In multi-group workflows, threshold() and gpsfloor() apply a full-vector positivity rule: every GPS component must meet the floor. Component plots compare the same GPS component across all observed treatment groups; observed-arm score ranges remain descriptive and do not determine the multi-group verdict.
- estimand(atc) is not uniquely defined for more than two treatment groups. Use estimand(att) with reference() for a named arm or define a binary contrast.
- Producer integrations are contract-checked and fail closed when the producer is absent or its state is stale or unsupported. teffects psmatch is not supported because it does not expose the PS prediction required by this package.
- Graph saving() uses the requested filename extension for an image; export tables with xlsx() or report() using .xlsx filenames. Generated graph and workbook files can overwrite existing files according to Stata's graph/export behavior.

## References

- Austin, P. C. 2009. “Balance diagnostics for comparing the distribution of baseline covariates between treatment groups in propensity-score matched samples.” Statistics in Medicine 28(25): 3083–3107.
- Austin, P. C. 2011. “An introduction to propensity score methods for reducing the effects of confounding in observational studies.” Multivariate Behavioral Research 46(3): 399–424.
- Austin, P. C., and E. A. Stuart. 2015. “Moving towards best practice when using inverse probability of treatment weighting (IPTW) using the propensity score to estimate causal treatment effects in observational studies.” Statistics in Medicine 34(28): 3661–3679.
- Crump, R. K., V. J. Hotz, G. W. Imbens, and O. A. Mitnik. 2009. “Dealing with limited overlap in estimation of average treatment effects.” Biometrika 96(1): 187–199.
- Li, F., and F. Li. 2019. “Propensity score weighting for causal inference with multiple treatments.” Annals of Applied Statistics 13(4): 2389–2415.
- McCaffrey, D. F., B. A. Griffin, D. Almirall, M. E. Slaughter, R. Ramchand, and L. F. Burgette. 2013. “A tutorial on propensity score estimation for multiple treatments using generalized boosted models.” Statistics in Medicine 32(19): 3388–3414.
- Greifer, N. 2026. cobalt: Covariate Balance Tables and Plots. R package. doi:10.32614/CRAN.package.cobalt.

## QA

QA suites and how to run them are documented in [`qa/README.md`](qa/README.md).

## Version History

- **v1.9.8** (28 Dec 2026): **Excel exports now format decimal cells with decimals instead of integers** (`0.000` for means/SMDs/KS, `0.00` for VRs, and decimal-matched formats for key/value sheets), and `_psdash_export_kv` runs `putexcel` quietly instead of printing a `file ... saved` line per cell. **`psdash balance, strategies()` now folds `[pweight=]`/`[iweight=]` sampling weights from auto-detected fits** (matching the balance table's adjusted SMDs and refusing `[fweight=]`), dodges strategy markers vertically so overlapping ATE/ATT/ATC points stay visible, and `matched` Love plots label their legend `"Matched"` instead of `"Unadjusted"`. **Graph polish and fixes:** `psdash weights, graph` aligns histogram bins across treatment arms on one shared origin and centers constant-weight bars inside the x-axis; dashboard legends (`colfirst`), notes (`size(small)`/`size(vsmall)`), wrapped multi-group y-axis titles, `Observed arm`/`GPS:` box-plot cues, and standalone multi-group title hierarchy are refined; `_psdash_pstyles` honours the rightmost `scheme()` in `graphoptions()`; and multi-group `N (Group ...):` headers align vertically.
- **v1.9.7** (17 Dec 2026): **`psdash balance ps, nowvar` after `logit` or `probit` runs again.** With `nowvar`, `noweights`, `wvar()` or `matched`, a single variable that is not the fitted treatment and holds non-integer values is read as the propensity score, as it is without those options; 1.9.6 took it for the treatment and refused it (1.9.5 failed with r(920) in large samples). `psdash weights ps, wvar(w)` after `logit` gets the same fix. **A treatment with more than 100 distinct values is refused with r(134)** before its levels are listed, on every route (manual, treatment-only, `teffects`, `logit`/`probit`, `mlogit`, `tmle`, `iivw`); an identifier given as the treatment used to run for a long time or fail with r(920).
- **v1.9.6** (16 Dec 2026): **Verdicts after `tte_weight, save_ps` can change from FAIL to PASS.** Rows whose score `tte` set to exactly 0 or 1 without a model (for example continued treatment when treatment is absorbing) are reported as constant-action rows in `r(n_constant_action)`, not as positivity violations, and leave the overlap table; rows without a saved score, such as a per-protocol grace period, are outside the risk set and no longer counted as incomplete. **Balance after `tmle` assesses factor terms level by level**, as after the other models; it used the mean of the category codes, which could hide a large imbalance. A covariate the model omitted for collinearity is again part of the automatic covariate list after `logit`, `probit`, `mlogit` and `teffects` (1.9.5 dropped it without a note), and a factor in a model fitted with a wildcard, range or abbreviation keeps its first non-base level. `teffects psmatch` is refused with its own message even after a wildcard covariate list, columns such as `__MYFLAG1` no longer stop psdash, and a propensity score given where the treatment belongs is named in the error instead of failing with r(920) in large samples.

- **v1.9.5** (14 Dec 2026) protects caller data and report workbooks on errors, checks fitted treatment levels and producer metadata, and keeps dashboard findings consistent with the panel that used each weight. Balance calculations are more stable under large shifts and unequal weights. Support, trimming and weight diagnostics preserve cutoff precision and handle extreme propensity scores without silently dropping rows.

- **v1.9.4** (29 Nov 2026): **An `fweight` is now refused the same way after every PS model.** When psdash reads the fit (the PS given alone after `logit`/`probit`, `psvars()` alone after `mlogit`, or nothing after `teffects`) and an `[fweight=]` fit would feed weights it generates (`detect`, `weights`, `balance`, `combined`), it exits with r(198), as after `teffects` since 1.9.3; 1.9.3 printed a note after `logit`/`probit`/`mlogit` and used unweighted IPW weights on the unexpanded rows. A frequency weight cannot be folded exactly (the Ns and ESS would count rows, not observations): `expand` the data, or name the treatment and PS and supply the analysis weight with `wvar()`. When you name the treatment and PS, psdash does not read the fit at all, as before. Commands that build no weights (`overlap`, `support` without `compare`) are unaffected. **`support, compare` follows the same rule for its pre/post ESS weights:** when psdash reads a `teffects`/`logit`/`probit` fit with `[pweight=]` or `[iweight=]` they now include the sampling weight (1.9.3 ignored it), and an `[fweight=]` fit is refused.
- **v1.9.3** (28 Nov 2026): Review fixes. **Balance and support keep base-marked interaction cells:** in a design without main effects, columns such as `1b.cat#c.x` (from `i.cat#c.x`) or `1b.cat#1.g` (from `i.cat#i.g`) are estimated by the model and are now assessed instead of silently dropped, for `covariates()` and for covariates detected after `teffects`; redundant cells that `fvexpand` marks omitted in `##` designs are still skipped. **Missing propensity scores under a supplied weight are counted:** in `weights`, `balance`, and `combined`, rows with a supplied or producer weight but a missing PS were dropped silently; they now count in `r(n_wt_dropped)` and add an "obs dropped (missing PS)" finding (which can turn the verdict to WARNING or FAIL), and `combined` returns `r(n_wt_dropped)`. **Detection:** after a `teffects ... atet` fit the reference follows the fit instead of defaulting to the lowest level (`e(control)` for a two-level treatment not coded 0/1, `e(treated)` with more than two arms), and `combined` passes it to every panel unless you give `reference()`; with a 0/1 positional PS, `psvars(p0 p1)` is validated and the P(A=1) column is used (`psvars(ps x)` with a non-probability column is refused); a binary positional PS outside [0,1] is refused at detection as in the run; `[pweight]`/`[iweight]` sampling weights of a `teffects`/`logit`/`probit`/`mlogit` fit are folded into auto-detected weights (an `fweight` is never folded: after `teffects` it is refused when weights are generated, after `logit`/`probit`/`mlogit` a note prints; use `expand` or `wvar()`); `psvars()` given without positional arguments after `teffects`/`tmle`/`ltmle` is an error instead of being ignored; an `ltmle` `estimand()` that contradicts the producer is refused; and a persisted `tmle`/`ltmle` dataset contract together with an active `teffects`/`logit` fit is refused as ambiguous (name the variables). **Weights and support:** a failing `trim()` no longer destroys the `replace()` target or leaves a partial `generate()` variable, and support `generate()` cannot overwrite a `psvars()` component. **Output:** multi-group `graphoptions()` containing quoted text no longer fails with r(198); the multi-group detailed graph's legend keys and combines follow a `scheme()` in `graphoptions()`; `r(min_ps_*)`/`r(max_ps_*)` equal the data values exactly; **`report()` now replaces an existing workbook** (stale panel sheets from an earlier run were kept beside a fresh Summary; sheets you added to that file are no longer preserved, but a run that ends in an error restores the previous workbook); an infinite variance ratio is exported to xlsx as `inf` instead of a blank cell; and the balance `xlsx()` export no longer prints one "file saved" line per cell. Help for `psvars()` with a binary treatment, `detail` in `weights`, and `r(n_wt_dropped)` now matches the code.
- **v1.9.2** (18 Nov 2026): Review fixes. **`estimand()` is case-insensitive everywhere:** `estimand(ATT)` previously failed with r(2000) in binary `weights`, `balance`, and `combined`, skipped the multi-group `stabilize` refusal for ATT weights, and in `support, compare` silently used ATE weights for the pre/post ESS; `r(estimand)` is now always lower case. **Changed returns:** `r(max_smd_raw)`, `r(max_smd_adj)`, `r(max_ks_raw)`, and `r(max_ks_adj)` are missing instead of 0 when no covariate has a defined SMD/KS; missing propensity scores are no longer counted in `r(n_ps_near_boundary)`; `psdash detect` now returns `r(n_estimation)` and `r(n_excluded)` after `teffects`/`logit`/`probit`/`mlogit`. **Detection:** after an active `tmle`/`ltmle` fit, producer metadata is read from `e()` only, so stale `_dta[]` characteristics no longer fill gaps; after `teffects`, an `if`/`in` that drops whole arms is an error, `control(1) atet` on a 0/1 treatment is diagnosed as `atc` (with a note) instead of `att` with the arms swapped, and treatment models without covariates such as `(treat, logit)` are detected; covariates parsed from `logit`/`probit`/`mlogit` command lines no longer pick up option or `if(...)` text, and grouped factor notation such as `i.(a b)` expands to its members instead of being dropped; after `logit`/`probit` a treatment not coded 0/1 is refused at detection, and an `mlogit` treatment coded 0/1 is the binary design. An `estimand()` that contradicts the weights of an `iivw_weight`/`msm_weight`/`tte_weight` producer (when those weights would be diagnosed, including by the `combined` balance panel; supply your own weights with `wvar()` to diagnose another estimand), a positional PS outside `psvars()`, a positional variable that is not the fitted treatment, `reference()` with more than one level, and `psdash , option` are errors instead of being ignored; `psvars()` with a binary treatment prints a note that it is ignored. **Support:** `compare` with a trim that keeps fewer than two observations in an arm exits 459 before touching the data, `generate()` is written only after the analysis succeeds (a failure no longer overwrites a `replace` target), the ESS comparison notes observations whose IPTW weight is undefined (PS exactly 0 or 1), and `crump` with no PS inside (0,1) errors without a false alpha note. **Graphs and output:** `xscale()` in weights `graphoptions()` now controls the axis as documented; the `distribution()` legend and combined figure follow a `scheme()` given in `graphoptions()`; multi-group Love plots with 10 or more arms keep visible markers; the multi-group mean-GPS table widens for long arm labels; a non-finite `bwidth()` is refused; `xlsx()` is still written when `saving()` fails in weights, balance, overlap, and support (the command still exits with the saving error); and a `title()` containing an odd number of double quotes works in `combined`, including the longitudinal route.
- **v1.9.1** (17 Nov 2026): Review fixes. **Balance numbers change in two edge cases:** a two-level covariate stored as a non-dyadic double (for example 0.1/0.3) that is constant within each arm no longer reports a huge SMD (now SMD undefined, status `UNDEFINED`), and a covariate constant on the sample (for example 0.3) no longer shows a false `IMBALANCED` under unequal weights (now SMD 0, VR missing, KS 0). The adjusted VR of a two-level covariate is undefined, like the raw VR, when an arm has a single weighted observation, and `r(max_vr_raw)`/`r(max_vr_adj)` are missing rather than 1 when no covariate has an assessable VR. Multi-group balance rows with an undefined SMD read `UNDEFINED` instead of `IMBALANCED`, and the VR-bounds summary line prints the bounds as given (0.45, not 0.5). Omitted terms (`o.x`) are skipped from balance. **`reference()` on a treatment coded 0/1 is now checked:** `reference(0)` is accepted and `reference(1)` (or a non-level) is an error on every route instead of being ignored; recode the treatment to make level 1 the reference. Multi-valued `teffects` no longer leaves `_psdash_ps_*` variables in the data; after `mlogit`, `psvars()` calls without a positional treatment generate IPTW weights (and `estimand(atc)` with more than two arms is refused); a weight expression such as `[fw=...]` in `e(cmdline)` is no longer read as a covariate. Two-level treatments not coded 0/1 now report `r(n_ps_boundary)`/`r(n_ps_near_boundary)` and the exact-boundary positivity finding in balance and weights. `strategies()` refuses a strategy whose weights are all zero in one arm (r(198)). With one variable, `distribution()` names its graph name_dist and takes `title()`, and a `name()` too long for the graph suffix is refused before any output (1.9.0 accepted it and failed late). Option validation: `trim(0)`, `truncate(0)`, support `threshold(-1)`/`qtrim(-1)` and other out-of-range values are errors instead of being read as omitted; `sheet()` names are checked against Excel's rules before any computation; combined `threshold()` is validated even when the balance panel is skipped; `generate()` in weights cannot overwrite a `psvars()` variable and errors before output without a modification option; support `generate()` cannot name an assessed covariate. Weights `xlsx()` adds p99, the max/mean ratio, ESS by arm, and the modified-weight rows, and multi-group weights with `iivwcomponent(visit)` print a note that the visit component is descriptive only. `psdash combined` reports `auto-generated` instead of internal `__00000#` names in `r(wvar)`, panel headers, and report sheets; an unwritable `report()` workbook no longer prints panels twice, blocks `saving()`, or posts `r(report)`, and the command exits with the write error. Longitudinal diagnostics accept float non-integer periods, return a missing `r(max_pct_outside)` when no period has both arms, and refuse `covariates()`, `psvars()`, a `reference()` other than 0, and an `estimand()` that differs from the producer's. A balance `title()` containing quotes, the compact multi-group overlap reshape listing, and an all-missing propensity score (now r(2000)) are fixed.
- **v1.9.0** (29 Oct 2026): Graph overhaul. **The binary `psdash combined` dashboard replaces its fourth panel**, which repeated the overlap density, with a Diagnostic Summary scorecard showing the verdict (identical to `r(verdict)`) and each executed panel's key metric and OK/Flag status; the support analysis, its findings, returns, and report sheet are unchanged, `supportgraph` restores the old panel, and with `nooverlap` the support graph takes the overlap cell. The support graph labels its x axis over the full 0 to 1 scale, so the Crump and common-support lines sit on the drawn axis (a user `xlabel()` still wins). Love plots fit the x range to 0, the threshold, and every plotted SMD instead of a symmetric range of at least ±0.5, show a shaded |SMD| < threshold band in place of the two red threshold lines, and scale their height with the number of covariates; multi-group Love plots offset each comparison within a row and join its unadjusted and adjusted markers. The distribution-balance graph has one shared legend, a non-redundant default title, and lighter dashed raw curves under solid weighted ones. Overlap histograms share bin edges across arms, and overlap graphs give the common-support bounds a legend key that stays a dashed line inside the dashboard. **Weight histograms now show within-arm fractions on both routes** (binary graphs used counts); each bar is a share of the whole arm even when the displayed axis cuts off the tail, a note counts the omitted weights (also when your `xlabel()` sets the upper limit), and the dashed weight = 1 line is explained in a note. **Arm colours follow the scheme's own order** (`white_tableau`: treated blue, control orange, a third group green) instead of always taking the sixth style (brown) for the second series; sequential schemes such as viridis, where the first two colours are nearly identical, keep the 1.8.0 order so arms stay distinguishable. Multi-group graphs use one arm-colour mapping everywhere, including the dashboard box plots, explain the red positivity-floor line, and the standalone multi-group overlap figure has larger text and a single shared legend. Dashboard panels wrap three-key legends onto two rows and graphs print horizontal y labels, so the dashboards also read cleanly under `s2color` and `s1mono`. `distribution()` accepts any valid `name()`, and Love plots with very large SMDs use power-of-ten axis steps. Numerical results are unchanged.
- **v1.8.0** (13 Oct 2026): `quietly psdash ...` now suppresses every panel warning line (including the second line of the exact-0/1 propensity-score warning and the two-line GPS-positivity warning), the IMBALANCED / UNDEFINED status cell of the balance table on the binary and multi-group routes, and the WARNING / IMBALANCED / FAIL verdict word (they were written in the error output class, which `quietly` does not silence); the findings stay in `r(warnings)`, `r(n_warnings)` and the verdict. Graph series colours now follow the active scheme (`scheme()` or `set scheme`) instead of fixed navy/cranberry, so default graphs change appearance; the second series uses the scheme's p6 style, which stays distinguishable from p1 in sequential schemes such as viridis. **Numbers change for existing msm users, even without post-event rows:** after msm_weight, `psdash combined` now diagnoses the truncated analysis weight msm_fit uses (`_msm_weight`) instead of the untruncated treatment weight (on msm_example, max weight 2.79 and ESS 3,998 instead of 6.65 and 3,809); `wvar(_msm_tw_weight)` restores the old numbers and is the right input when deciding on truncation. The output and `r(weight_role)` say which weight was diagnosed, and diagnostics are restricted to msm's risk set (`_msm_risk_var` in contract 1.1, `_msm_decision_risk` in 1.0), so legitimate post-event rows no longer force FAIL. Love-plot rows use variable labels, shortened past 40 characters and disambiguated when two are equal (`varnames` restores names); balance accepts `nograph`; the support graph labels its reference lines; the compact multi-group overlap legend is readable; unlabelled multi-group weight legends no longer print literal quotes.
- **v1.7.5** (9 Oct 2026): Help References now give a DOI for every entry.
- **v1.7.4** (30 Sep 2026): One-arm zero variances now count as variance imbalance (infinite ratios use `.a`); both-arm constants retain their undefined VR convention. Weighted balance normalizes each covariate's available-case weights within each arm, preserving diagnostics under extreme positive rescaling. Crump trimming selects the first empirical inequality crossing on an ascending 0.001 grid through 0.500 and errors if no crossing retains observations. Balance row headers now say `SMD status` to distinguish the row's SMD check from the panel verdict.

<details>
<summary>Earlier versions</summary>

- **v1.7.3** (29 Sep 2026): Review fixes. Common-support bounds are compared with the data as exact values, so the observation that defines an overlap or support bound is no longer counted outside it (overlap, support, `qtrim()`, `generate()`, multi-group, and longitudinal periods), and `r(lower_bound)`/`r(upper_bound)`/`r(overlap_lower)`/`r(overlap_upper)` are exact. Two-valued covariates stored as non-integer doubles, such as centred indicators, are now treated as binary. A treatment-only `psdash balance` call with `matched` no longer requires a propensity score or reads a stale model, and a `strategies()` overlay whose weight is undefined at an exact 0/1 propensity score now exits with error 459 instead of plotting a silently smaller sample. Balance-table columns stay separated when values are negative and align under the wider matched header, and with `ks` the table now shows the adjusted (weighted) KS column that the adjusted maximum summarizes. Multi-group Love plots, including the dashboard balance panel, show raw and adjusted SMDs per contrast named with the treatment's value labels; value labels are printed verbatim everywhere (a label containing a double quote no longer stops multi-group output). Weight-histogram frequency axes print whole counts, and the help now states that the pooled SMD denominator matches the `cobalt` default only for the ATE.
- **v1.7.2** (9 Sep 2026): Release-review fixes. Weight ESS, CV, and SD remain stable at extreme scales, including arm and period summaries. Detection clears stale metadata, rejects unusable samples, and preserves error codes. Missing balance and truncation cutoffs are rejected. Combined reports retain every sheet title, and workbook failures retain analytical results; longitudinal diagnostics reject ambiguous period row names and unavailable cross-sectional controls. Help contracts and QA failure reporting were tightened, with new regression coverage.
- **v1.7.1** (4 Sep 2026): Comprehensive audit remediation. Multi-group boundary and missing-weight paths now fail closed without erasing positivity findings; weights and balance expose complete exclusion ledgers, and weights returns both extreme-tail counts. All advertised covariate endpoints accept factor-variable notation, support comparison propagates exact design-mapping failures, reduced-arm `mlogit` samples fail consistently, and detect reports stable automatic-weight labels. Genuine saved TMLE/LTMLE contracts can be rediscovered after reload. QA now resolves both producers through `targetlearn`, separates runner aggregates from leaf assertion totals, derives shipped ado coverage from the manifest, and validates workbook, PDF, and PNG contents. Method prose and leaf examples were expanded and corrected.
- **v1.7.0** (3 Sep 2026): Fail-closed resolve contract for `iivwcomponent()`. `psdash weights` now refuses a call that supplies both `wvar()` and `iivwcomponent()` instead of silently letting the component selection overwrite the explicit weight variable, and it no longer falls back to the raw `_dta[_iivw_*]` characteristics when `_psdash_detect` has not verified the iivw producer contract, so unsigned or stale metadata can no longer select the weight a diagnostic reports on. New internal helper `_psdash_require_meta`.
- **v1.6.9** (30 Aug 2026): Review remediation. The dispatcher and detector restore `varabbrev` on every successful path, `support, compare` rejects calls without binary trimming, quoted overlap/support titles round-trip through Excel exports, export helpers clean up workbook resources, and stored-result tables render within Viewer width limits.
- **v1.6.8** (11 Aug 2026): Compact overlap legend correction. Multi-group compact overlap box plots, including the PS Overlap panel in combined dashboards, now place treatment-group legend entries on one row by default.
- **v1.6.7** (11 Aug 2026): Detailed multi-group graph correction. Standalone overlap and support graphs now place three GPS components in one filled row, use component-specific data ranges instead of extending every axis to an irrelevant positivity floor, align histogram bins within each component, and render clean titles without literal compound-quote markup.
- **v1.6.6** (11 Aug 2026): Dashboard graph correction. Multi-group combined dashboards now use one readable graph region each for overlap and support instead of nesting two three-panel composites, graph titles no longer retain literal quote markup, and compact weight histograms compare within-arm fractions on data-driven round axes with a clearly annotated remote-tail display cap. Standalone multi-group density detail and all numerical diagnostics are unchanged.
- **v1.6.5** (10 Aug 2026): Crump boundary correction. Exact propensity scores of zero or one no longer qualify for the alpha-zero full-sample shortcut; the positive-threshold search excludes them, including in row-level support indicators. The help and README now state the alpha-zero eligibility rule.
- **v1.6.4** (10 Aug 2026): Detection and support correction. Explicit treatment-only balance/weight calls no longer consume stale estimation state; built-in propensity-model contexts honor `e(sample)`; Crump trimming represents the full-sample alpha-zero solution; equal point support is accepted; and multi-treatment references are corrected.
- **v1.6.3** (10 Aug 2026): Bug fix. Multi-group overlap and support graph exports now pass `saving()` paths without adding a second layer of quotes, so valid absolute and nested paths export successfully.
- **v1.6.2** (09 Aug 2026): Producer and verdict-contract correction. Automatic iivw detection now accepts verified contract versions 2 and 3, restoring compatibility with current iivw releases. The combined dashboard now applies overlapmax(), essmin(), and imbalmax() in place of the corresponding panel defaults while retaining independent findings, and multi-group verdicts no longer use the descriptive observed-arm overlap scalarization.
- **v1.6.1** (29 Jul 2026): Method and efficiency correction. Binary balance now uses (b-a)^2 p(1-p) rather than Stata's sample-variance inflation, and adjusted continuous variance ratios use the scale-invariant unbiased weighted variance instead of normalized aweight variance. Exact PS boundaries now enter the machine-readable findings contract, and balance rejects undefined auto-generated weights rather than silently dropping those rows. Multi-treatment overlap/support now compare every GPS component across every observed treatment group, return the K-by-K r(gps_means) table, and reserve the legacy observed-arm scalarization for descriptive output only. Balance reuses sorted empirical CDFs and reference-group summaries; Crump trimming uses one sorted cumulative-sum pass rather than repeated full-data scans.
- **v1.6.0** (26 Jul 2026): Independent-audit remediation. Binary psvars() orientation is now mapped by treatment level and validated, multi-group overlap reports full-vector generalized positivity, stabilize is refused for auto-generated ATT/ATC weights, multi-group support generation uses the GPS-positivity region, longitudinal result matrices are keyed by period value, and balance reports covariate missingness. combined gains gpsfloor() and forwards it to overlap and support. The common-scale SMD convention is documented without the previous citation error, and return-surface documentation is corrected.
- **v1.5.0** (22 Jul 2026): Release-readiness hardening. Producer auto-detection now calls the producer's validity guard and enforces a centralized contract-version matrix; unsupported, stale, unsigned, or unavailable producer state fails closed. Multi-arm threshold trimming uses the full generalized propensity-score vector, combined dashboards use one complete-case sample and return its attrition ledger, and longitudinal diagnostics reject nonpositive weights while reporting period-by-arm ESS and missingness. Excel exports contain typed numeric cells and complete raw/adjusted balance metrics.
- **v1.4.1** (07 Jul 2026): Usability and transparency fixes. estimand(atc) with a multi-valued treatment now explains that ATC is not uniquely defined for more than two groups and recommends estimand(att) with reference(). name() and saving() accept a redundant trailing replace suboption, and combined-command help documents inherited per-panel returns.
- **v1.4.0** (01 Jul 2026): Methodological hardening. balance computes a weighted Kolmogorov-Smirnov statistic, excludes binary covariates from the variance-ratio count, and adds configurable vrbounds(). weights adds configurable extreme-weight cutoffs and a scale-free maximum-to-mean ratio. support adds quantile-based common support and refines the Crump alpha grid.
- **v1.3.0** (14 Jun 2026): Added psdash detect, combined, dryrun, machine-readable combined verdicts and thresholds, report(), multi-strategy Love plots, distributional balance plots, smdmatrix(), support, compare, and Excel export.
- **v1.2.1** (14 Jun 2026): Documentation polish clarified graph export behavior, per-subcommand graph defaults, and validator-note comments in sample blocks.
- **v1.2.0** (14 Jun 2026): Added longitudinal dataset-contract auto-detection after msm_weight and tte_weight, save_ps, with period-by-period overlap and weight diagnostics.
- **v1.1.0** (29 May 2026): Added iivw dataset-contract auto-detection, psdash weights, iivwcomponent(), iivw source labels, and focused iivw contract support.
- **v1.0.2** (17 May 2026): Rejected invalid manual estimands, added multi-group treatment-level validation, and made demo path handling relocatable with failure-safe cleanup.
- **v1.0.1** (06 May 2026): Hardened PS detection and validation, fixed teffects binary PS orientation and K=2 non-0/1 auto-weights, and corrected support-threshold and binary variance-ratio handling.
- **v1.0.0** (29 Apr 2026): Initial release with five subcommands.

</details>

## Author

Timothy P Copeland, Karolinska Institutet

Questions and bug reports: [GitHub issues](https://github.com/tpcopeland/Stata-Tools/issues). Please include the first line of `which psdash` and your Stata version.

To cite: Copeland TP. *psdash: Propensity-score diagnostics in one dashboard*. Stata-Tools, https://github.com/tpcopeland/Stata-Tools/tree/main/psdash. Please give the version you used (`which psdash` prints it).

## License

MIT (see [LICENSE](../LICENSE))
