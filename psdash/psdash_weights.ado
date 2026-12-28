*! psdash_weights Version 1.9.8  2026/12/28
*! IPTW weight diagnostics - distribution, ESS, extreme weights, trimming
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass
*! Adapted from: iptw_diag v1.0.5

/*
DESCRIPTION:
    Comprehensive diagnostics for inverse probability of treatment weights (IPTW).
    Assesses weight distribution, calculates effective sample size, detects
    extreme weights, and provides weight trimming/stabilization utilities.

    Supports binary (0/1) and multi-group (K >= 2) treatments.

SYNTAX:
    psdash weights [treatment] [psvar] [if] [in] , [options]

    Treatment and PS can be auto-detected from teffects/logit/probit context.
    Weights are auto-generated from PS if not specified.

Options:
    wvar(varname)       - Weight variable (auto-generated from PS if omitted)
    trim(#)             - Trim weights at specified percentile (50-99.9)
    truncate(#)         - Truncate weights at maximum value
    stabilize           - Calculate stabilized weights
    generate(name)      - Name for trimmed/stabilized weight variable
    replace             - Allow replacing existing variable
    reference(string)   - Reference group for multi-group (default: lowest level)
    detail              - Show detailed percentile distribution
    graph               - Display weight distribution histogram
    saving(string)      - Save graph to file
    xlabel(numlist)     - Custom x-axis labels for graph
    scheme(string)      - Graph scheme
    graphoptions(string)- Additional graph options
    name(string)        - Graph name (default: psdash_weights)

STORED RESULTS (binary):
    r(N)            - Number of observations
    r(N_treated)    - Number in treatment group
    r(N_control)    - Number in control group
    r(mean_wt)      - Mean weight
    r(sd_wt)        - SD of weights
    r(min_wt)       - Minimum weight
    r(max_wt)       - Maximum weight
    r(cv)           - Coefficient of variation
    r(ess)          - Effective sample size
    r(ess_pct)      - ESS as percentage of N
    r(ess_treated)  - ESS for treated group
    r(ess_control)  - ESS for control group
    r(ess_pct_treated)  - ESS percentage for treated group
    r(ess_pct_control)  - ESS percentage for control group
    r(n_extreme)    - Number of extreme weights (>10)
    r(pct_extreme)  - Percentage of extreme weights
    r(p1), r(p5), r(p95), r(p99) - Percentiles
    r(wvar)         - Weight variable name, or "auto-generated" if temporary

STORED RESULTS (multi-group, additional/changed):
    r(K)                    - Number of treatment groups
    r(N_group_<lev>)        - Per-group N
    r(ess_group_<lev>)      - Per-group ESS
    r(ess_pct_group_<lev>)  - Per-group ESS percentage
    r(levels)               - Space-separated list of treatment levels
    r(reference)            - Reference group level
*/

program define psdash_weights, rclass
    version 16.0
    local _vao = c(varabbrev)
    set varabbrev off
    * Stata's graph, density and ROC commands write legacy globals.
    foreach _g in S_1 S_2 S_3 S_4 T_gm_fix_span {
        local _saved_`_g' : copy global `_g'
    }
    local _psdash_side_rc = 0
    local _psdash_return_mode ""
    local _psd_owned_ps ""

    capture noisily {
    _psdash_check_tempvars

    * SYNTAX PARSING
    syntax [anything] [if] [in], ///
        [Wvar(varname) ///
         TRIM(string) ///
         TRUNCate(string) ///
         STABilize ///
         GENerate(name) ///
         replace ///
         REFerence(string) ///
         DETail ///
         GRaph ///
         SAVing(string) ///
         xlabel(numlist) ///
         SCHeme(string) ///
         GRAPHOPTions(string asis) ///
         name(string) ///
         COMPACT ///
         xlsx(string) ///
         sheet(string) ///
         ESTImand(string) ///
         EXTreme(string) ///
         PSVars(varlist numeric) ///
         IIVWComponent(string) ///
         _PANEL]
    * v1.9.2: estimand() is case-insensitive. Lowercase once here so every
    * downstream comparison (weight formula, stabilize guard) sees one form;
    * estimand(ATT) used to reach a 2000 on binary data and bypass the
    * multi-group stabilize guard.
    local estimand = strlower(strtrim(`"`estimand'"'))

    * Stata accepts _all as a name but treats it as every column in drop.
    if "`generate'" == "_all" {
        display as error "generate() cannot be _all"
        exit 198
    }

    if ustrregexm("`generate'", "^__[0-9A-Z]{6}") {
        display as error "generate() cannot use Stata's temporary variable prefix"
        exit 198
    }

    if "`xlsx'" != "" {
        _psdash_validate_path, path(`"`xlsx'"') option(xlsx) extension(xlsx)
    }
    if `"`macval(sheet)'"' != "" _psdash_validate_sheet, sheet(`"`macval(sheet)'"')
    if `"`macval(sheet)'"' == "" local sheet "Weights"

    * trim()/truncate(): 0 is the internal "omitted" value, so an explicit
    * value is range-checked here before it can collide with that sentinel
    * (trim(0) and truncate(0) used to be ignored at rc 0).
    if `"`trim'"' != "" {
        capture confirm number `trim'
        local _trim_num = real(`"`trim'"')
        if _rc | missing(`_trim_num') | `_trim_num' < 50 | `_trim_num' > 99.9 {
            display as error "trim() must be between 50 and 99.9"
            exit 198
        }
        local trim = `_trim_num'
    }
    else local trim 0
    if `"`truncate'"' != "" {
        capture confirm number `truncate'
        if _rc | missing(real(`"`truncate'"')) | real(`"`truncate'"') <= 0 {
            display as error "truncate() must be positive"
            exit 198
        }
    }
    else local truncate 0
    * generate() names a modified weight; without a modification it is an
    * error, reported before any table is printed (binary and multi-group).
    if "`generate'" != "" & `trim' == 0 & `truncate' == 0 & "`stabilize'" == "" {
        display as error "generate() requires trim(), truncate(), or stabilize"
        exit 198
    }

    * Extreme-weight thresholds (absolute scale). Defaults suit stabilized weights;
    * for unstabilized ATE weights set extreme() to larger cutoffs.
    local exthi 10
    local extvhi 20
    if "`extreme'" != "" {
        * numlist validates and expands ranges but rounds its result. For a
        * pair of literals, keep their exact values for the > comparisons.
        numlist "`extreme'", min(2) max(2) range(>0) ascending
        local expanded "`r(numlist)'"
        gettoken exthi extvhi : extreme
        local extvhi = strtrim("`extvhi'")
        if missing(real("`exthi'"), real("`extvhi'")) {
            gettoken exthi extvhi : expanded
            local extvhi = strtrim("`extvhi'")
        }
    }

    * The user-supplied wvar() has to be remembered before any auto-detection
    * can overwrite the local (PSDASH-02).
    local wvar_supplied = ("`wvar'" != "")
    local wvar_user "`wvar'"

    if "`iivwcomponent'" != "" {
        local iivwcomponent = strlower("`iivwcomponent'")
        if !inlist("`iivwcomponent'", "treatment", "final", "visit") {
            display as error "iivwcomponent() must be treatment, final, or visit"
            exit 198
        }
        * PSDASH-02 (2026-09-02 audit): iivwcomponent() used to overwrite an
        * explicit wvar() with a characteristic-selected variable, returning
        * rc 0 and diagnosing a weight the user never asked for. Two named
        * inputs that disagree is a user error, not a precedence question.
        if `wvar_supplied' {
            display as error "wvar() and iivwcomponent() both name the weight variable to diagnose"
            display as error "  wvar(`wvar_user') was supplied explicitly, and"
            display as error "  iivwcomponent(`iivwcomponent') selects a weight from the iivw contract"
            display as error "  specify one or the other"
            exit 198
        }
    }

    * MARK SAMPLE
    tempvar touse ps_auto wt_auto mg_ps_fallback
    * Accept twoway-style name(x, replace) / saving(f, replace) gracefully
    _psdash_strip_replace, option(name) value(`"`name'"')
    local name `"`r(value)'"'
    _psdash_strip_replace, option(saving) value(`"`saving'"')
    local saving `"`r(value)'"'

    mark `touse' `if' `in'  // validator-note: mark+markout pattern is equivalent to marksample

    * AUTO-DETECT PS COMPONENTS
    * For weights, user may provide treatment + wvar without a PS variable.
    * The detect helper requires psvar for manual mode, so handle the
    * treatment-only + wvar case ourselves before falling through to detect.
    local _manual_mg = 0
    local _n_pos_args : word count `anything'
    * R-PSD-2: after logit/probit, a lone variable that is not the fitted
    * treatment and holds non-integer values is the user's predicted score,
    * exactly as auto-detection reads it without these options. Hand it to
    * detection; the treatment-only route would refuse it as a treatment.
    local _one_is_ps = 0
    if `_n_pos_args' == 1 & inlist("`e(cmd)'", "logit", "probit", "logistic") {
        capture confirm numeric variable `anything', exact
        if !_rc & "`anything'" != "`e(depvar)'" {
            quietly count if `touse' & !missing(`anything') & ///
                `anything' != floor(`anything')
            local _one_is_ps = (r(N) > 0)
        }
    }
    if `_n_pos_args' == 1 & !`_one_is_ps' & "`wvar'" != "" {
        local ref_manual_opt ""
        if "`reference'" != "" local ref_manual_opt "reference(`reference')"
        local estimand_manual_opt ""
        if "`estimand'" != "" local estimand_manual_opt "estimand(`estimand')"
        _psdash_manual_detect `anything' if `touse', ///
            `ref_manual_opt' `estimand_manual_opt'
        local treatment "`r(treatment)'"
        local psvar ""
        local source "`r(source)'"
        local estimand = strlower("`r(estimand)'")
        local wvar_auto "0"
        local multigroup "`r(multigroup)'"
        local K = r(K)
        local levels "`r(levels)'"
        local mg_reference "`r(reference)'"
        local _manual_mg = 1
    }
    else if `_n_pos_args' == 0 & "`wvar'" != "" {
        * No positional args but wvar specified: need estimation context
        * Fall through to _psdash_detect which handles e(cmd) detection
        local _manual_mg = 0
    }

    local psvars_opt ""
    if "`psvars'" != "" {
        local psvars_opt "psvars(`psvars')"
    }

    if !`_manual_mg' {
        _psdash_detect `anything' , wvar(`wvar') samplevar(`touse') ///
            estimand(`estimand') psout(`ps_auto') wout(`wt_auto') getwvar ///
            reference(`reference') `psvars_opt'

        local treatment "`_psd_treatment'"
        local psvar "`_psd_psvar'"
        local source "`_psd_source'"
        * RB-05: estimation-sample exclusion ledger (set by detect for teffects)
        local n_estimation "`_psd_n_estimation'"
        local n_excluded "`_psd_n_excluded'"
        if "`estimand'" == "" local estimand = strlower("`_psd_estimand'")
        local wvar_auto "0"

        * Pick up multi-group detection results
        local multigroup "`_psd_multigroup'"
        if "`multigroup'" == "" local multigroup "0"
        local K = real("`_psd_K'")
        if missing(`K') local K = 2
        local levels "`_psd_levels'"
        local mg_reference "`_psd_reference'"
    }

    * v1.9.2: psvars() names generalized-PS components, which only a
    * multi-group treatment uses; say so instead of ignoring it silently.
    * After mlogit on a 0/1 treatment, detect takes the PS from psvars(),
    * so the note is only for a psvars() that was not used.
    local _psv_used : list psvar in psvars
    if "`psvar'" == "" local _psv_used 0
    if "`psvars'" != "" & "`multigroup'" == "0" & "`_panel'" == "" & !`_psv_used' {
        display as text "note: psvars() applies to multi-group treatments only; ignored for this binary treatment"
    }

    local iivw_component "`_psd_iivw_component'"
    local iivw_treatment_wvar "`_psd_iivw_treatment_wvar'"
    local iivw_final_wvar "`_psd_iivw_final_wvar'"
    local iivw_visit_wvar "`_psd_iivw_visit_wvar'"

    * Use detected weights or auto-generate from PS
    if "`wvar'" == "" & "`_psd_wvar'" != "" {
        local wvar "`_psd_wvar'"
        local wvar_auto "`_psd_wvar_auto'"
    }
    else if "`wvar'" == "" & "`psvar'" != "" & "`multigroup'" == "0" {
        * Auto-generate IPTW weights from PS (binary only; multi-group requires wvar)
        quietly {
            gen double `wt_auto' = .
            if "`estimand'" == "ate" {
                replace `wt_auto' = 1 / `psvar' ///
                    if `treatment' == 1 & `psvar' > 0 & `touse'
                replace `wt_auto' = 1 / (1 - `psvar') ///
                    if `treatment' == 0 & `psvar' < 1 & `touse'
            }
            else if "`estimand'" == "att" {
                replace `wt_auto' = 1 ///
                    if `treatment' == 1 & `touse'
                replace `wt_auto' = `psvar' / (1 - `psvar') ///
                    if `treatment' == 0 & `psvar' < 1 & `touse'
            }
            else if "`estimand'" == "atc" {
                replace `wt_auto' = (1 - `psvar') / `psvar' ///
                    if `treatment' == 1 & `psvar' > 0 & `touse'
                replace `wt_auto' = 1 ///
                    if `treatment' == 0 & `touse'
            }
        }
        local wvar "`wt_auto'"
        local wvar_auto "1"
    }

    if "`source'" == "iivw" & "`iivw_component'" == "" {
        local iivw_component "treatment"
    }

    if "`iivwcomponent'" != "" {
        local iivw_weighted : char _dta[_iivw_weighted]
        if "`iivw_weighted'" != "1" {
            display as error "iivwcomponent() requires current iivw_weight metadata"
            display as error "  rerun iivw_weight, or specify wvar() directly"
            exit 198
        }
        * Resolve contract (Critical Rule 14, PSDASH-02). These three names
        * used to fall back to the raw _dta[_iivw_*] characteristics whenever
        * _psdash_detect left them empty -- which is precisely when the
        * producer verifier refused the metadata, or when the explicit-wvar
        * branch above skipped detect altogether. Reading them here trusted
        * exactly the unsigned, possibly hand-written or stale state that
        * _psdash_verify_producer exists to reject. The component names now
        * come only from the verified detect run.

        if "`iivwcomponent'" == "treatment" {
            local iivw_selected_wvar "`iivw_treatment_wvar'"
            local iivw_component "treatment"
        }
        else if "`iivwcomponent'" == "final" {
            local iivw_selected_wvar "`iivw_final_wvar'"
            local iivw_component "final"
        }
        else if "`iivwcomponent'" == "visit" {
            local iivw_selected_wvar "`iivw_visit_wvar'"
            local iivw_component "visit"
        }

        if "`iivw_selected_wvar'" == "" {
            display as error "iivwcomponent(`iivwcomponent') is unavailable in the verified iivw metadata"
            if "`iivwcomponent'" == "visit" {
                display as error "  visit weights are available after IIW/FIPTIW, not IPTW-only"
            }
            else if "`iivwcomponent'" == "treatment" {
                display as error "  treatment weights require iivw_weight with treat() and treat_cov()"
            }
        }
        _psdash_require_meta explicit "iivwcomponent(`iivwcomponent')" ///
            "`iivwcomponent' weight variable=`iivw_selected_wvar'"
        confirm variable `iivw_selected_wvar'
        confirm numeric variable `iivw_selected_wvar'
        local wvar "`iivw_selected_wvar'"
        local wvar_auto "0"
    }

    * Track all multigroup PS inputs so output-name guards can protect them.
    local mg_psvars_all ""
    if "`multigroup'" != "0" {
        local _mg_det_psvars ""
        foreach lev of local levels {
            local this_ps "`_psd_ps_`lev''"
            if "`this_ps'" != "" {
                local _mg_det_psvars "`_mg_det_psvars' `this_ps'"
            }
        }
        local _mg_det_opt ""
        if "`_mg_det_psvars'" != "" {
            local _mg_det_opt "detpsvars(`_mg_det_psvars')"
        }
        local _mg_psvar_opt ""
        if "`psvar'" != "" {
            local _mg_psvar_opt "psvar(`psvar')"
        }
        _psdash_mgps_map, multigroup(`multigroup') k(`K') levels(`levels') ///
            treatment(`treatment') samplevar(`touse') `_mg_psvar_opt' ///
            `_mg_det_opt' fallbackps(`mg_ps_fallback') allowempty
        local mg_psvars_all "`r(mg_psvars_all)'"
    }

    if "`wvar'" == "" {
        display as error "weight variable required"
        display as error "  specify wvar() or provide a propensity score variable"
        exit 198
    }

    * Restrict PS diagnostics to rows with nonmissing treatment and every PS
    * component used by the requested weight.
    markout `touse' `treatment'
    * RB-09: a supplied weight is not derived from the PS, so a row lost only
    * to a missing PS component is a dropped weight; ledger it below.
    local n_ps_dropped = 0
    tempvar _touse_pre_ps
    quietly gen byte `_touse_pre_ps' = `touse'
    if "`multigroup'" != "0" & "`mg_psvars_all'" != "" {
        markout `touse' `mg_psvars_all'
    }
    else if "`psvar'" != "" markout `touse' `psvar'
    if "`wvar_auto'" != "1" {
        quietly count if `_touse_pre_ps' & !`touse'
        local n_ps_dropped = r(N)
    }
    drop `_touse_pre_ps'

    * Positivity warnings (when PS is available: any two-arm treatment; for
    * K=2 with non-0/1 codes the boundary counts of P(A=level|X) and its
    * complement coincide)
    local n_ps_boundary = 0
    local n_ps_near = 0
    local _ps_checked = 0
    if "`psvar'" != "" & ("`multigroup'" == "0" | `K' == 2) {
        _psdash_pscheck `psvar' if `touse', nowarn
        local n_ps_boundary = r(n_ps_boundary)
        local n_ps_near = r(n_ps_near)
        local _ps_checked = 1
    }

    * RB-09: account for observations whose weight is undefined (missing) BEFORE
    * they are silently dropped by the markout below.
    *  - An AUTO-generated weight that is missing at an exact 0/1 PS boundary is a
    *    genuinely non-existent weight for the requested estimand, not a diagnostic
    *    to run on a smaller sample -> reject. (Rows missing because their PS is
    *    missing -- e.g. outside a teffects e(sample), RB-05 -- are NOT boundary
    *    rows, so they are excluded from this test and dropped as intended.)
    *  - A user-supplied weight with missing values is surfaced as an exclusion
    *    finding rather than dropped without a word.
    local n_wt_undefined = 0
    local n_wt_dropped = 0
    if "`psvar'" != "" & "`multigroup'" == "0" & "`wvar_auto'" == "1" {
        quietly count if `touse' & missing(`wvar') & (`psvar' == 0 | `psvar' == 1)
        local n_wt_undefined = r(N)
        if `n_wt_undefined' > 0 {
            display as error "`n_wt_undefined' observation(s) have an undefined propensity-based weight"
            display as error "  (propensity score at an exact 0 or 1 boundary). The weight for the"
            display as error "  requested estimand does not exist at these values, so a diagnostic"
            display as error "  computed after dropping them would describe a different sample."
            display as error "  Trim the boundary observations ({cmd:psdash support, crump}) or supply"
            display as error "  a weight variable explicitly before requesting weight diagnostics."
            exit 459
        }
    }
    else if "`multigroup'" != "0" & "`wvar_auto'" == "1" {
        local _ps_idx = 1
        foreach _lev of local levels {
            local _own_ps : word `_ps_idx' of `mg_psvars_all'
            if "`_own_ps'" != "" {
                quietly count if `touse' & `treatment' == `_lev' & ///
                    missing(`wvar') & `_own_ps' == 0
                local n_wt_undefined = `n_wt_undefined' + r(N)
            }
            local _ps_idx = `_ps_idx' + 1
        }
        if `n_wt_undefined' > 0 {
            display as error "`n_wt_undefined' observation(s) have an undefined propensity-based weight"
            display as error "  an observed treatment arm has an exact-zero own-arm propensity score."
            display as error "  Trim those observations or supply valid weights explicitly;"
            display as error "  weight diagnostics cannot silently change the analysis sample."
            exit 459
        }
    }
    * A positive propensity can still overflow on inversion. Once all
    * required scores are present, an auto weight must exist on every row.
    quietly count if `touse' & missing(`wvar')
    if "`wvar_auto'" == "1" & r(N) > 0 {
        display as error "`r(N)' automatic weight(s) are missing despite nonmissing propensity scores"
        display as error "  check for very small probabilities or supply valid weights explicitly"
        exit 459
    }
    if "`wvar_auto'" != "1" local n_wt_dropped = r(N)
    * n_wt_dropped is the whole supplied-weight exclusion ledger: missing
    * weight (n_wt_dropped - n_ps_dropped) plus missing PS (n_ps_dropped).
    local n_wt_dropped = `n_wt_dropped' + `n_ps_dropped'

    * Mark out missing weights after PS diagnostics have been computed on
    * the intended PS sample.
    markout `touse' `wvar'

    quietly count if `touse'
    if r(N) == 0 {
        display as error "no observations"
        exit 2000
    }
    local N = r(N)

    * BRANCH: BINARY vs MULTI-GROUP
    if "`multigroup'" == "0" {
    * BINARY PATH (unchanged from v1.1.9)

    * Validate treatment is binary
    capture assert inlist(`treatment', 0, 1) if `touse'
    if _rc {
        display as error "treatment must be binary (0/1)"
        exit 198
    }

    * Validate both treatment groups present with minimum size
    quietly count if `treatment' == 1 & `touse'
    if r(N) < 2 {
        display as error "each treatment group must have at least 2 observations"
        exit 2001
    }
    quietly count if `treatment' == 0 & `touse'
    if r(N) < 2 {
        display as error "each treatment group must have at least 2 observations"
        exit 2001
    }

    * Check weights are non-negative. Individual zero weights are valid for
    * boundary PS in ATT/ATC, but each group needs positive total weight.
    quietly summarize `wvar' if `touse'
    if r(min) < 0 {
        display as error "weights cannot be negative"
        exit 198
    }
    if r(sum) <= 0 {
        display as error "weights must have positive total weight"
        exit 198
    }
    quietly summarize `wvar' if `touse' & `treatment' == 1
    if r(sum) <= 0 {
        display as error "treated observations must have positive total weight"
        exit 198
    }
    quietly summarize `wvar' if `touse' & `treatment' == 0
    if r(sum) <= 0 {
        display as error "control observations must have positive total weight"
        exit 198
    }

    * Validate trim percentile
    if `trim' != 0 {
        if `trim' < 50 | `trim' > 99.9 {
            display as error "trim() must be between 50 and 99.9"
            exit 198
        }
    }

    * Validate truncate value
    if `truncate' != 0 {
        if missing(`truncate') | `truncate' <= 0 {
            display as error "truncate() must be positive"
            exit 198
        }
    }

    * Check for conflicting modification options
    if `trim' != 0 & `truncate' != 0 {
        display as error "cannot specify both trim() and truncate()"
        exit 198
    }
    if "`stabilize'" != "" & (`trim' != 0 | `truncate' != 0) {
        display as error "cannot combine stabilize with trim() or truncate()"
        exit 198
    }
    * RB-12: stabilize multiplies each arm's weights by that arm's marginal
    * treatment probability -- the ATE stabilization sw = P(A=a)/P(A=a|X), which
    * is defined only on the 1/PS scale. ATT and ATC weights are odds ratios with
    * a constant weight of 1 in the target arm; no stabilization of this form
    * exists for them. The old code applied the ATE formula regardless and printed
    * its cautionary note ONLY for user-supplied weights, so auto-generated
    * ATT/ATC weights were silently rescaled at rc=0. Refuse when the estimand is
    * known not to be ATE; keep the note when the supplied weights' scale is
    * unknown.
    if "`stabilize'" != "" & "`wvar_auto'" == "1" ///
        & inlist("`estimand'", "att", "atc") {
        display as error "stabilize is not defined for estimand(`estimand') weights"
        display as error "  stabilize rescales unstabilized 1/PS (ATE) weights by the marginal"
        display as error "  P(treatment); `estimand' weights are already normalized to 1 in the"
        display as error "  target arm, so that formula does not apply."
        display as error "  use estimand(ate) with stabilize, or trim()/truncate() for `estimand'."
        exit 198
    }

    * Validate generate is provided when modification requested
    if (`trim' != 0 | `truncate' != 0 | "`stabilize'" != "") & "`generate'" == "" {
        display as error "generate() required with trim(), truncate(), or stabilize"
        exit 198
    }

    * Prevent generate from overwriting input variables
    if "`generate'" != "" & (`trim' != 0 | `truncate' != 0 | "`stabilize'" != "") {
        if "`generate'" == "`wvar'" {
            display as error "generate() cannot be the same as the weight variable"
            exit 198
        }
        if "`generate'" == "`treatment'" {
            display as error "generate() cannot be the same as the treatment variable"
            exit 198
        }
        foreach _ps_in in `psvar' `_psd_ps_0' `_psd_ps_1' `psvars' {
            if "`generate'" == "`_ps_in'" {
                display as error "generate() cannot be the same as the propensity score variable"
                exit 198
            }
        }
        if substr("`generate'", 1, 8) == "_psdash_" {
            display as error "generate() cannot use the reserved _psdash_ prefix"
            exit 198
        }
    }

    * Validate generate variable name
    if "`generate'" != "" & "`replace'" == "" ///
        & (`trim' != 0 | `truncate' != 0 | "`stabilize'" != "") {
        capture confirm new variable `generate'
        if _rc {
            display as error "variable `generate' already exists; use replace option"
            exit 110
        }
    }

    * Set defaults
    if "`name'" == "" local name "psdash_weights"
    local source_label "`source'"
    local component_label ""
    local weight_xtitle "IPTW Weight"
    local graph_title "IPTW Weight Distribution"
    if "`source'" == "iivw" | "`iivwcomponent'" != "" {
        local iivw_wtype : char _dta[_iivw_weighttype]
        local iivw_wtype = strupper("`iivw_wtype'")
        if "`iivw_component'" == "" local iivw_component "treatment"
        if "`iivw_component'" == "treatment" {
            local source_label "iivw treatment model"
            local component_label "treatment IPTW (`wvar')"
        }
        else if "`iivw_component'" == "final" {
            local source_label "iivw final analysis weight"
            local component_label "final `iivw_wtype' (`wvar')"
            local weight_xtitle "Final analysis weight"
            local graph_title "Final Analysis Weight Distribution"
        }
        else if "`iivw_component'" == "visit" {
            local source_label "iivw visit-intensity model"
            local component_label "visit-intensity IIW (`wvar')"
            local weight_xtitle "Visit-intensity weight"
            local graph_title "Visit-Intensity Weight Distribution"
            display as text "note: iivwcomponent(visit) is descriptive only; PS overlap/support do not apply"
        }
    }

    * CALCULATE WEIGHT STATISTICS (binary)
    _psdash_weights_stats, wvar(`wvar') treatment(`treatment') ///
        samplevar(`touse') n(`N') exthi(`exthi') extvhi(`extvhi')
    local mean_wt : display %21x r(mean_wt)
    local sd_wt = r(sd_wt)
    local min_wt : display %21x r(min_wt)
    local max_wt : display %21x r(max_wt)
    local p1 : display %21x r(p1)
    local p5 : display %21x r(p5)
    local p10 : display %21x r(p10)
    local p25 : display %21x r(p25)
    local p50 : display %21x r(p50)
    local p75 : display %21x r(p75)
    local p90 : display %21x r(p90)
    local p95 : display %21x r(p95)
    local p99 : display %21x r(p99)
    local cv = r(cv)
    local n_treated = r(n_treated)
    local n_control = r(n_control)
    local mean_wt_t = r(mean_wt_t)
    local sd_wt_t = r(sd_wt_t)
    local min_wt_t = r(min_wt_t)
    local max_wt_t = r(max_wt_t)
    local mean_wt_c = r(mean_wt_c)
    local sd_wt_c = r(sd_wt_c)
    local min_wt_c = r(min_wt_c)
    local max_wt_c = r(max_wt_c)
    local ess : display %21x r(ess)
    local ess_pct : display %21x r(ess_pct)
    local ess_t : display %21x r(ess_t)
    local ess_pct_t : display %21x r(ess_pct_t)
    local ess_c : display %21x r(ess_c)
    local ess_pct_c : display %21x r(ess_pct_c)
    local n_extreme = r(n_extreme)
    local pct_extreme : display %21x r(pct_extreme)
    local n_very_extreme = r(n_very_extreme)
    local max_ratio = r(max_ratio)

    * DISPLAY OUTPUT (binary)
    display as text _n "IPTW Weight Diagnostics"
    local wvar_label "`wvar'"
    if "`wvar_auto'" == "1" local wvar_label "auto-generated"
    if `"`: char `wvar'[_psdash_label]'"' != "" local wvar_label "auto-generated"
    display as text "Weight variable:   " as result "`wvar_label'"
    if "`component_label'" != "" {
        display as text "Weight component:  " as result "`component_label'"
    }
    display as text "Treatment:         " as result "`treatment'"
    display as text "Observations:      " as result %10.0fc `N'
    if "`source'" != "manual" | "`iivwcomponent'" != "" {
        display as text "Source:            " as result "`source_label'"
    }
    display ""

    * Weight distribution summary
    display as text "{hline 70}"
    display as text "Weight Distribution Summary"
    display as text "{hline 70}"
    display as text %25s "" %15s "Overall" %15s "Treated" %15s "Control"
    display as text "{hline 70}"
    display as text %25s "N" ///
        as result %15.0fc `N' %15.0fc `n_treated' %15.0fc `n_control'
    display as text %25s "Mean" ///
        as result %15.3f `mean_wt' %15.3f `mean_wt_t' %15.3f `mean_wt_c'
    display as text %25s "SD" ///
        as result %15.3f `sd_wt' %15.3f `sd_wt_t' %15.3f `sd_wt_c'
    display as text %25s "Min" ///
        as result %15.3f `min_wt' %15.3f `min_wt_t' %15.3f `min_wt_c'
    display as text %25s "Max" ///
        as result %15.3f `max_wt' %15.3f `max_wt_t' %15.3f `max_wt_c'
    display as text "{hline 70}"
    display ""

    * Percentile distribution
    if "`detail'" != "" {
        display as text "{hline 50}"
        display as text "Percentile Distribution (Overall)"
        display as text "{hline 50}"
        display as text %15s "Percentile" %15s "Weight"
        display as text "{hline 50}"
        display as text %15s "1%" as result %15.3f `p1'
        display as text %15s "5%" as result %15.3f `p5'
        display as text %15s "10%" as result %15.3f `p10'
        display as text %15s "25%" as result %15.3f `p25'
        display as text %15s "50% (median)" as result %15.3f `p50'
        display as text %15s "75%" as result %15.3f `p75'
        display as text %15s "90%" as result %15.3f `p90'
        display as text %15s "95%" as result %15.3f `p95'
        display as text %15s "99%" as result %15.3f `p99'
        display as text "{hline 50}"
        display ""
    }

    * Effective sample size
    display as text "{hline 70}"
    display as text "Effective Sample Size (ESS)"
    display as text "{hline 70}"
    display as text %25s "" %15s "Overall" %15s "Treated" %15s "Control"
    display as text "{hline 70}"
    display as text %25s "ESS" ///
        as result %15.1f `ess' %15.1f `ess_t' %15.1f `ess_c'
    display as text %25s "ESS % of N" ///
        as result %14.1f `ess_pct' "%" %14.1f `ess_pct_t' "%" %14.1f `ess_pct_c' "%"
    display as text "{hline 70}"
    display ""

    * Extreme weights
    display as text "{hline 50}"
    display as text "Extreme Weight Detection"
    display as text "{hline 50}"
    local _eh `exthi'
    local _evh `extvhi'
    display as text "Coefficient of Variation: " as result %8.3f `cv'
    display as text "Max / mean weight ratio:  " as result %8.2f `max_ratio'
    display as text "Weights > `_eh':             " as result %8.0f `n_extreme' ///
        as text " (" as result %5.2f `pct_extreme' as text "%)"
    display as text "Weights > `_evh':             " as result %8.0f `n_very_extreme'
    display as text "{hline 50}"

    * Warnings (RB-01: every warning-worthy condition becomes a machine-readable
    * finding; ANY finding forces a non-Acceptable verdict and enters r(warnings).)
    display ""
    local _pf ""
    local _pfn = 0
    if `ess_pct' < 50 {
        display as text "{err}Warning: ESS is less than 50% of N. Consider trimming weights.{txt}"
        local _pf `"`_pf' | overall ESS `=string(`ess_pct',"%4.1f")'% < 50%"'
        local ++_pfn
    }
    * Per-arm ESS collapse: an aggregate ESS can mask one destroyed arm (B5).
    local _min_arm_ess : display %21x min(`ess_pct_t', `ess_pct_c')
    if `_min_arm_ess' < 50 & `_min_arm_ess' < . {
        display as text "{err}Warning: minimum per-arm ESS is `=string(`_min_arm_ess',"%4.1f")'% of N (arm collapse).{txt}"
        local _pf `"`_pf' | min per-arm ESS `=string(`_min_arm_ess',"%4.1f")'% < 50%"'
        local ++_pfn
    }
    if `cv' > 1 {
        display as text "{err}Warning: High CV indicates substantial weight variability.{txt}"
        local _pf `"`_pf' | weight CV `=string(`cv',"%5.2f")' > 1"'
        local ++_pfn
    }
    if `n_extreme' > 0 {
        display as text "{err}Warning: `n_extreme' extreme weights detected (>`_eh').{txt}"
        local _pf `"`_pf' | `n_extreme' extreme weights > `_eh'"'
        local ++_pfn
    }
    if `n_very_extreme' > 0 {
        display as text "{err}Warning: Maximum weight exceeds `_evh'. Consider truncation.{txt}"
        local _pf `"`_pf' | max weight exceeds `_evh'"'
        local ++_pfn
    }
    * RB-09: a max/mean weight ratio at or above 20 means a single observation
    * carries >= 20x the mean weight and dominates the weighted estimate -- an
    * explicit, scale-invariant dominance threshold that was printed but never
    * entered the verdict.
    if `max_ratio' >= 20 & `max_ratio' < . {
        display as text "{err}Warning: max/mean weight ratio `=string(`max_ratio',"%5.1f")' >= 20 (a single weight dominates).{txt}"
        local _pf `"`_pf' | max/mean weight ratio `=string(`max_ratio',"%5.1f")' >= 20"'
        local ++_pfn
    }
    * Exact PS boundaries violate strict positivity. Whether the observed
    * estimand-specific weight is undefined depends on treatment assignment;
    * n_wt_undefined/n_wt_dropped record that narrower failure separately.
    if "`n_ps_boundary'" != "" {
        if `n_ps_boundary' > 0 {
            display as text "{err}Warning: `n_ps_boundary' observation(s) at an exact PS boundary violate strict positivity.{txt}"
            local _pf `"`_pf' | `n_ps_boundary' exact-PS-boundary positivity violation(s)"'
            local ++_pfn
        }
    }
    if "`n_ps_near'" != "" {
        if `n_ps_near' > 0 {
            display as text "Note: `n_ps_near' additional observation(s) have PS < 0.01 or > 0.99."
        }
    }
    * RB-09: user-supplied weights that were missing (and therefore dropped) are
    * surfaced rather than silently reducing the analysis N.
    local _n_wtmiss = `n_wt_dropped' - `n_ps_dropped'
    if `_n_wtmiss' > 0 {
        display as text "{err}Warning: `_n_wtmiss' observation(s) dropped for a missing weight.{txt}"
        local _pf `"`_pf' | `_n_wtmiss' obs dropped (missing weight)"'
        local ++_pfn
    }
    if `n_ps_dropped' > 0 {
        display as text "{err}Warning: `n_ps_dropped' observation(s) with a supplied weight dropped for a missing propensity score.{txt}"
        local _pf `"`_pf' | `n_ps_dropped' obs dropped (missing PS)"'
        local ++_pfn
    }
    local _pf = strtrim("`_pf'")
    if substr("`_pf'", 1, 1) == "|" local _pf = strtrim(substr("`_pf'", 2, .))
    local _weights_findings `"`_pf'"'
    local _weights_nfind = `_pfn'

    * Verdict (WARNING on ANY finding, not ESS alone)
    if `_pfn' > 0 {
        display as text _n "Weights: " as text "{err}WARNING{txt}" ///
            as text " (ESS = " as result %4.1f `ess_pct' as text "% of N; " ///
            as result `_pfn' as text " finding(s))"
        display as text "  Consider: {cmd:psdash weights, trim(99) generate(w_trim)} or {cmd:psdash weights, truncate(#) generate(w_trunc)}"
    }
    else {
        display as text _n "Weights: " as result "Acceptable" ///
            as text " (ESS = " as result %4.1f `ess_pct' as text "% of N)"
    }

    * WEIGHT TRIMMING/STABILIZATION (binary)

    if "`stabilize'" != "" & "`wvar_auto'" != "1" {
        display as text "Note: stabilize multiplies the supplied weights by the marginal P(treatment);"
        display as text "      this is correct only for unstabilized inverse-probability weights (1/PS scale)."
    }
    if `trim' != 0 | `truncate' != 0 | "`stabilize'" != "" {
        _psdash_weights_modify, wvar(`wvar') treatment(`treatment') ///
            samplevar(`touse') n(`N') generate(`generate') ///
            wvarlabel("`wvar_label'") trim(`trim') truncate(`truncate') ///
            `stabilize' `replace'
        local new_mean : display %21x r(new_mean)
        local new_sd = r(new_sd)
        local new_min : display %21x r(new_min)
        local new_max : display %21x r(new_max)
        local new_cv = r(new_cv)
        local new_ess : display %21x r(new_ess)
        local new_ess_pct : display %21x r(new_ess_pct)
        local action "`r(action)'"

        display ""
        display as text "{hline 70}"
        display as text "Modified Weight Statistics: `generate'"
        display as text "`action'"
        display as text "{hline 70}"
        display as text %25s "Statistic" %15s "Original" %15s "Modified"
        display as text "{hline 70}"
        display as text %25s "Mean" ///
            as result %15.3f `mean_wt' %15.3f `new_mean'
        display as text %25s "SD" ///
            as result %15.3f `sd_wt' %15.3f `new_sd'
        display as text %25s "Max" ///
            as result %15.3f `max_wt' %15.3f `new_max'
        display as text %25s "CV" ///
            as result %15.3f `cv' %15.3f `new_cv'
        display as text %25s "ESS" ///
            as result %15.1f `ess' %15.1f `new_ess'
        display as text %25s "ESS % of N" ///
            as result %14.1f `ess_pct' "%" %14.1f `new_ess_pct' "%"
        display as text "{hline 70}"

    }

    * WEIGHT DISTRIBUTION GRAPH (binary)
    if "`graph'" == "" {
        if "`saving'" != "" {
            display as text "note: saving() ignored without graph option"
        }
        if "`xlabel'" != "" {
            display as text "note: xlabel() ignored without graph option"
        }
    }

    if "`graph'" != "" {
        capture noisily {
            quietly {
                * Display range only: every statistic stays on all weights.
                _psdash_weights_graph, wvar(`wvar') treatment(`treatment') ///
                    touse(`touse') levels(1 0) labels("Treated" "Control") ///
                    maxwt(`max_wt') minwt(`min_wt') p99(`p99') exthi(`exthi') ///
                    n(`N') name(`name') xtitle(`"`weight_xtitle'"') ///
                    title(`"`graph_title'"') xlabel(`xlabel') ///
                    scheme(`scheme') graphoptions(`graphoptions') `_panel'
                local _wg_note `"`r(axis_note)'"'

                if "`saving'" != "" {
                    _psdash_graph_export, saving("`saving'")
                }
            }
            if `"`_wg_note'"' != "" display as text `"`_wg_note'"'
        }
        local graph_rc = _rc
        if `graph_rc' {
            local _psdash_side_rc = `graph_rc'
        }
    }

    * EXPORT TO EXCEL (binary, O1)
    * v1.9.2: the table export does not depend on the graph: a failed
    * saving() no longer skips xlsx(); the first failing rc is still returned.
    if "`xlsx'" != "" {
        capture noisily {
            local _xk `""Treatment" "Total N" "N (treated)" "N (control)" "Mean weight" "SD weight" "Min weight" "Max weight" "CV" "ESS" "ESS % of N" "ESS % (treated)" "ESS % (control)" "Weights > extreme (N)" "Weights > extreme (%)" "Weights > very-extreme (N)" "p1" "p5" "p95" "p99" "Max/mean weight ratio" "ESS (treated)" "ESS (control)""'
            local _xv `""`treatment'" "`N'" "`n_treated'" "`n_control'" "`=string(`mean_wt',"%8.4f")'" "`=string(`sd_wt',"%8.4f")'" "`=string(`min_wt',"%8.4f")'" "`=string(`max_wt',"%8.4f")'" "`=string(`cv',"%6.3f")'" "`=string(`ess',"%8.1f")'" "`=string(`ess_pct',"%5.1f")'" "`=string(`ess_pct_t',"%5.1f")'" "`=string(`ess_pct_c',"%5.1f")'" "`n_extreme'" "`=string(`pct_extreme',"%5.2f")'" "`n_very_extreme'" "`=string(`p1',"%8.4f")'" "`=string(`p5',"%8.4f")'" "`=string(`p95',"%8.4f")'" "`=string(`p99',"%8.4f")'" "`=string(`max_ratio',"%8.2f")'" "`=string(`ess_t',"%8.1f")'" "`=string(`ess_c',"%8.1f")'""'
            if "`generate'" != "" {
                local _xk `"`_xk' "Modified weight" "Modified mean" "Modified SD" "Modified max" "Modified CV" "Modified ESS" "Modified ESS % of N""'
                local _xv `"`_xv' "`generate'" "`=string(`new_mean',"%8.4f")'" "`=string(`new_sd',"%8.4f")'" "`=string(`new_max',"%8.4f")'" "`=string(`new_cv',"%6.3f")'" "`=string(`new_ess',"%8.1f")'" "`=string(`new_ess_pct',"%5.1f")'""'
            }
            _psdash_export_kv, xlsx("`xlsx'") sheet("`macval(sheet)'") ///
                title("Weight Diagnostics") keys(`_xk') vals(`_xv')
            noisily display as text _n "Weights table exported to: " as result "`xlsx'"
        }
        local xlsx_rc = _rc
        if `xlsx_rc' & `_psdash_side_rc' == 0 local _psdash_side_rc = `xlsx_rc'
    }

    local _psdash_return_mode "binary"

    } // end binary path
    else {
    * MULTI-GROUP PATH (K >= 2 non-binary treatment)

    * Validate both weights and all groups
    quietly summarize `wvar' if `touse'
    if r(min) < 0 {
        display as error "weights cannot be negative"
        exit 198
    }
    if r(sum) <= 0 {
        display as error "weights must have positive total weight"
        exit 198
    }

    foreach lev of local levels {
        quietly count if `treatment' == `lev' & `touse'
        if r(N) < 2 {
            display as error "group `lev' must have at least 2 observations"
            exit 2001
        }
        quietly summarize `wvar' if `touse' & `treatment' == `lev'
        if r(sum) <= 0 {
            display as error "group `lev' must have positive total weight"
            exit 198
        }
    }

    * Validate trim percentile
    if `trim' != 0 {
        if `trim' < 50 | `trim' > 99.9 {
            display as error "trim() must be between 50 and 99.9"
            exit 198
        }
    }

    * Validate truncate value
    if `truncate' != 0 {
        if missing(`truncate') | `truncate' <= 0 {
            display as error "truncate() must be positive"
            exit 198
        }
    }

    * Check for conflicting modification options
    if `trim' != 0 & `truncate' != 0 {
        display as error "cannot specify both trim() and truncate()"
        exit 198
    }
    if "`stabilize'" != "" & (`trim' != 0 | `truncate' != 0) {
        display as error "cannot combine stabilize with trim() or truncate()"
        exit 198
    }
    * RB-12 (multi-group): see the binary branch. Multi-arm ATT weights are
    * e_ref(X)/e_own(X) with weight 1 in the reference arm, so the per-arm
    * marginal rescaling stabilize applies is an ATE-only operation here too.
    if "`stabilize'" != "" & "`wvar_auto'" == "1" ///
        & inlist("`estimand'", "att", "atc") {
        display as error "stabilize is not defined for estimand(`estimand') weights"
        display as error "  stabilize rescales unstabilized 1/GPS (ATE) weights by the marginal"
        display as error "  P(A=a); `estimand' weights are already normalized to 1 in the target"
        display as error "  arm, so that formula does not apply."
        display as error "  use estimand(ate) with stabilize, or trim()/truncate() for `estimand'."
        exit 198
    }

    * Validate generate
    if (`trim' != 0 | `truncate' != 0 | "`stabilize'" != "") & "`generate'" == "" {
        display as error "generate() required with trim(), truncate(), or stabilize"
        exit 198
    }

    if "`generate'" != "" & (`trim' != 0 | `truncate' != 0 | "`stabilize'" != "") {
        * psvars() is reserved on every route, including treatment+wvar()
        local reserved_names "`wvar' `treatment' `mg_psvars_all' `psvars'"
        local reserved_names : list uniq reserved_names
        foreach reserved of local reserved_names {
            if "`reserved'" == "" continue
            if "`generate'" == "`reserved'" {
                if "`reserved'" == "`wvar'" {
                    display as error "generate() cannot be the same as the weight variable"
                }
                else if "`reserved'" == "`treatment'" {
                    display as error "generate() cannot be the same as the treatment variable"
                }
                else {
                    display as error "generate() cannot be the same as `reserved'"
                }
                exit 198
            }
        }
        if substr("`generate'", 1, 8) == "_psdash_" {
            display as error "generate() cannot use the reserved _psdash_ prefix"
            exit 198
        }
    }

    if "`generate'" != "" & "`replace'" == "" ///
        & (`trim' != 0 | `truncate' != 0 | "`stabilize'" != "") {
        capture confirm new variable `generate'
        if _rc {
            display as error "variable `generate' already exists; use replace option"
            exit 110
        }
    }

    if "`name'" == "" local name "psdash_weights"
    local source_label "`source'"
    local component_label ""
    local weight_xtitle "IPTW Weight"
    local graph_title "IPTW Weight Distribution (Multi-Group)"
    if "`source'" == "iivw" | "`iivwcomponent'" != "" {
        local iivw_wtype : char _dta[_iivw_weighttype]
        local iivw_wtype = strupper("`iivw_wtype'")
        if "`iivw_component'" == "" local iivw_component "treatment"
        if "`iivw_component'" == "treatment" {
            local source_label "iivw treatment model"
            local component_label "treatment IPTW (`wvar')"
        }
        else if "`iivw_component'" == "final" {
            local source_label "iivw final analysis weight"
            local component_label "final `iivw_wtype' (`wvar')"
            local weight_xtitle "Final analysis weight"
            local graph_title "Final Analysis Weight Distribution"
        }
        else if "`iivw_component'" == "visit" {
            local source_label "iivw visit-intensity model"
            local component_label "visit-intensity IIW (`wvar')"
            local weight_xtitle "Visit-intensity weight"
            local graph_title "Visit-Intensity Weight Distribution"
            display as text "note: iivwcomponent(visit) is descriptive only; PS overlap/support do not apply"
        }
    }

    * CALCULATE WEIGHT STATISTICS (multi-group)
    _psdash_weights_stats, wvar(`wvar') treatment(`treatment') ///
        samplevar(`touse') n(`N') levels(`levels') multigroup(`multigroup') ///
        exthi(`exthi') extvhi(`extvhi')
    local mean_wt : display %21x r(mean_wt)
    local sd_wt = r(sd_wt)
    local min_wt : display %21x r(min_wt)
    local max_wt : display %21x r(max_wt)
    local p1 : display %21x r(p1)
    local p5 : display %21x r(p5)
    local p10 : display %21x r(p10)
    local p25 : display %21x r(p25)
    local p50 : display %21x r(p50)
    local p75 : display %21x r(p75)
    local p90 : display %21x r(p90)
    local p95 : display %21x r(p95)
    local p99 : display %21x r(p99)
    local cv = r(cv)
    local ess : display %21x r(ess)
    local ess_pct : display %21x r(ess_pct)
    local n_extreme = r(n_extreme)
    local pct_extreme : display %21x r(pct_extreme)
    local n_very_extreme = r(n_very_extreme)
    local max_ratio = r(max_ratio)
    foreach lev of local levels {
        local n_group_`lev' = r(n_group_`lev')
        local mean_wt_`lev' = r(mean_wt_`lev')
        local sd_wt_`lev' = r(sd_wt_`lev')
        local min_wt_`lev' = r(min_wt_`lev')
        local max_wt_`lev' = r(max_wt_`lev')
        local ess_`lev' : display %21x r(ess_`lev')
        local ess_pct_`lev' : display %21x r(ess_pct_`lev')
    }

    * DISPLAY (multi-group)
    display as text _n "IPTW Weight Diagnostics (Multi-Group)"
    local wvar_label "`wvar'"
    if "`wvar_auto'" == "1" local wvar_label "auto-generated"
    if `"`: char `wvar'[_psdash_label]'"' != "" local wvar_label "auto-generated"
    display as text "Weight variable:   " as result "`wvar_label'"
    if "`component_label'" != "" {
        display as text "Weight component:  " as result "`component_label'"
    }
    display as text "Treatment:         " as result "`treatment'" as text " (`K' groups, ref = `mg_reference')"
    display as text "Observations:      " as result %10.0fc `N'
    if "`source'" != "manual" | "`iivwcomponent'" != "" {
        display as text "Source:            " as result "`source_label'"
    }
    display ""

    * Dynamic column width: Overall + one column per group
    * Column width = 15 chars each
    local tbl_width = 25 + 15 + 15 * `K'
    local tbl_width = min(`tbl_width', 120)

    * Weight distribution summary
    display as text "{hline `tbl_width'}"
    display as text "Weight Distribution Summary"
    display as text "{hline `tbl_width'}"

    * Header row
    display as text %25s "" %15s "Overall" _c
    foreach lev of local levels {
        * Value label, verbatim and inert ("Group #" without a value label)
        local vallbl : value label `treatment'
        local _lbl_default "`lev'"
        if "`vallbl'" == "" local _lbl_default "Group `lev'"
        _psdash_label_text, variable(`treatment') level(`lev') ///
            default(`_lbl_default')
        local lbl_`lev' `"`r(text)'"'
        display as text %15s "`lbl_`lev''" _c
    }
    display ""
    display as text "{hline `tbl_width'}"

    * N row
    display as text %25s "N" as result %15.0fc `N' _c
    foreach lev of local levels {
        display as result %15.0fc `n_group_`lev'' _c
    }
    display ""

    * Mean row
    display as text %25s "Mean" as result %15.3f `mean_wt' _c
    foreach lev of local levels {
        display as result %15.3f `mean_wt_`lev'' _c
    }
    display ""

    * SD row
    display as text %25s "SD" as result %15.3f `sd_wt' _c
    foreach lev of local levels {
        display as result %15.3f `sd_wt_`lev'' _c
    }
    display ""

    * Min row
    display as text %25s "Min" as result %15.3f `min_wt' _c
    foreach lev of local levels {
        display as result %15.3f `min_wt_`lev'' _c
    }
    display ""

    * Max row
    display as text %25s "Max" as result %15.3f `max_wt' _c
    foreach lev of local levels {
        display as result %15.3f `max_wt_`lev'' _c
    }
    display ""
    display as text "{hline `tbl_width'}"
    display ""

    * Percentile distribution
    if "`detail'" != "" {
        display as text "{hline 50}"
        display as text "Percentile Distribution (Overall)"
        display as text "{hline 50}"
        display as text %15s "Percentile" %15s "Weight"
        display as text "{hline 50}"
        display as text %15s "1%" as result %15.3f `p1'
        display as text %15s "5%" as result %15.3f `p5'
        display as text %15s "10%" as result %15.3f `p10'
        display as text %15s "25%" as result %15.3f `p25'
        display as text %15s "50% (median)" as result %15.3f `p50'
        display as text %15s "75%" as result %15.3f `p75'
        display as text %15s "90%" as result %15.3f `p90'
        display as text %15s "95%" as result %15.3f `p95'
        display as text %15s "99%" as result %15.3f `p99'
        display as text "{hline 50}"
        display ""
    }

    * Effective sample size
    display as text "{hline `tbl_width'}"
    display as text "Effective Sample Size (ESS)"
    display as text "{hline `tbl_width'}"

    display as text %25s "" %15s "Overall" _c
    foreach lev of local levels {
        display as text %15s "`lbl_`lev''" _c
    }
    display ""
    display as text "{hline `tbl_width'}"

    display as text %25s "ESS" as result %15.1f `ess' _c
    foreach lev of local levels {
        display as result %15.1f `ess_`lev'' _c
    }
    display ""

    display as text %25s "ESS % of N" as result %14.1f `ess_pct' "%" _c
    foreach lev of local levels {
        display as result %14.1f `ess_pct_`lev'' "%" _c
    }
    display ""
    display as text "{hline `tbl_width'}"
    display ""

    * Extreme weights
    display as text "{hline 50}"
    display as text "Extreme Weight Detection"
    display as text "{hline 50}"
    local _eh `exthi'
    local _evh `extvhi'
    display as text "Coefficient of Variation: " as result %8.3f `cv'
    display as text "Max / mean weight ratio:  " as result %8.2f `max_ratio'
    display as text "Weights > `_eh':             " as result %8.0f `n_extreme' ///
        as text " (" as result %5.2f `pct_extreme' as text "%)"
    display as text "Weights > `_evh':             " as result %8.0f `n_very_extreme'
    display as text "{hline 50}"

    * Warnings (RB-01: propagate every printed warning into a machine-readable
    * finding list; ANY finding forces a non-Acceptable verdict + r(warnings).)
    display ""
    local _pf ""
    local _pfn = 0
    if `ess_pct' < 50 {
        display as text "{err}Warning: ESS is less than 50% of N. Consider trimming weights.{txt}"
        local _pf `"`_pf' | overall ESS `=string(`ess_pct',"%4.1f")'% < 50%"'
        local ++_pfn
    }
    * RB-09: an aggregate ESS can mask one collapsed arm in the multi-group path
    * exactly as in the binary path (B5). Flag the minimum per-group ESS.
    local _min_grp_ess = .
    foreach lev of local levels {
        if `ess_pct_`lev'' < `_min_grp_ess' local _min_grp_ess `ess_pct_`lev''
    }
    if `_min_grp_ess' < 50 & `_min_grp_ess' < . {
        display as text "{err}Warning: minimum per-group ESS is `=string(`_min_grp_ess',"%4.1f")'% of N (group collapse).{txt}"
        local _pf `"`_pf' | min per-group ESS `=string(`_min_grp_ess',"%4.1f")'% < 50%"'
        local ++_pfn
    }
    if `cv' > 1 {
        display as text "{err}Warning: High CV indicates substantial weight variability.{txt}"
        local _pf `"`_pf' | weight CV `=string(`cv',"%5.2f")' > 1"'
        local ++_pfn
    }
    if `n_extreme' > 0 {
        display as text "{err}Warning: `n_extreme' extreme weights detected (>`_eh').{txt}"
        local _pf `"`_pf' | `n_extreme' extreme weights > `_eh'"'
        local ++_pfn
    }
    local _n_wtmiss = `n_wt_dropped' - `n_ps_dropped'
    if `_n_wtmiss' > 0 {
        display as text "{err}Warning: `_n_wtmiss' observation(s) dropped for a missing weight.{txt}"
        local _pf `"`_pf' | `_n_wtmiss' obs dropped (missing weight)"'
        local ++_pfn
    }
    if `n_ps_dropped' > 0 {
        display as text "{err}Warning: `n_ps_dropped' observation(s) with a supplied weight dropped for a missing propensity score.{txt}"
        local _pf `"`_pf' | `n_ps_dropped' obs dropped (missing PS)"'
        local ++_pfn
    }
    * RB-09: max/mean weight ratio dominance threshold (multi-group).
    if `max_ratio' >= 20 & `max_ratio' < . {
        display as text "{err}Warning: max/mean weight ratio `=string(`max_ratio',"%5.1f")' >= 20 (a single weight dominates).{txt}"
        local _pf `"`_pf' | max/mean weight ratio `=string(`max_ratio',"%5.1f")' >= 20"'
        local ++_pfn
    }
    if `n_very_extreme' > 0 {
        display as text "{err}Warning: Maximum weight exceeds `_evh'. Consider truncation.{txt}"
        local _pf `"`_pf' | max weight exceeds `_evh'"'
        local ++_pfn
    }
    * K=2 with non-0/1 codes: the same positivity finding as the binary path.
    if `_ps_checked' {
        if `n_ps_boundary' > 0 {
            display as text "{err}Warning: `n_ps_boundary' observation(s) at an exact PS boundary violate strict positivity.{txt}"
            local _pf `"`_pf' | `n_ps_boundary' exact-PS-boundary positivity violation(s)"'
            local ++_pfn
        }
        if `n_ps_near' > 0 {
            display as text "Note: `n_ps_near' additional observation(s) have PS < 0.01 or > 0.99."
        }
    }
    local _pf = strtrim("`_pf'")
    if substr("`_pf'", 1, 1) == "|" local _pf = strtrim(substr("`_pf'", 2, .))
    local _weights_findings `"`_pf'"'
    local _weights_nfind = `_pfn'

    * Verdict (WARNING on ANY finding, not ESS alone)
    if `_pfn' > 0 {
        display as text _n "Weights: " as text "{err}WARNING{txt}" ///
            as text " (ESS = " as result %4.1f `ess_pct' as text "% of N; " ///
            as result `_pfn' as text " finding(s))"
        display as text "  Consider: {cmd:psdash weights, trim(99) generate(w_trim)} or {cmd:psdash weights, truncate(#) generate(w_trunc)}"
    }
    else {
        display as text _n "Weights: " as result "Acceptable" ///
            as text " (ESS = " as result %4.1f `ess_pct' as text "% of N)"
    }

    * WEIGHT TRIMMING/STABILIZATION (multi-group)
    if "`stabilize'" != "" & "`wvar_auto'" != "1" {
        display as text "Note: stabilize multiplies the supplied weights by the marginal P(A=a);"
        display as text "      this is correct only for unstabilized inverse-probability weights (1/GPS scale)."
    }
    if `trim' != 0 | `truncate' != 0 | "`stabilize'" != "" {
        _psdash_weights_modify, wvar(`wvar') treatment(`treatment') ///
            samplevar(`touse') n(`N') generate(`generate') ///
            wvarlabel("`wvar_label'") trim(`trim') truncate(`truncate') ///
            `stabilize' `replace' levels(`levels') multigroup(`multigroup')
        local new_mean : display %21x r(new_mean)
        local new_sd = r(new_sd)
        local new_min : display %21x r(new_min)
        local new_max : display %21x r(new_max)
        local new_cv = r(new_cv)
        local new_ess : display %21x r(new_ess)
        local new_ess_pct : display %21x r(new_ess_pct)
        local action "`r(action)'"

        display ""
        display as text "{hline 70}"
        display as text "Modified Weight Statistics: `generate'"
        display as text "`action'"
        display as text "{hline 70}"
        display as text %25s "Statistic" %15s "Original" %15s "Modified"
        display as text "{hline 70}"
        display as text %25s "Mean" ///
            as result %15.3f `mean_wt' %15.3f `new_mean'
        display as text %25s "SD" ///
            as result %15.3f `sd_wt' %15.3f `new_sd'
        display as text %25s "Max" ///
            as result %15.3f `max_wt' %15.3f `new_max'
        display as text %25s "CV" ///
            as result %15.3f `cv' %15.3f `new_cv'
        display as text %25s "ESS" ///
            as result %15.1f `ess' %15.1f `new_ess'
        display as text %25s "ESS % of N" ///
            as result %14.1f `ess_pct' "%" %14.1f `new_ess_pct' "%"
        display as text "{hline 70}"

    }

    * WEIGHT DISTRIBUTION GRAPH (multi-group)
    if "`graph'" == "" {
        if "`saving'" != "" {
            display as text "note: saving() ignored without graph option"
        }
        if "`xlabel'" != "" {
            display as text "note: xlabel() ignored without graph option"
        }
    }

    if "`graph'" != "" {
        capture noisily {
            quietly {
                * Display range only: every statistic stays on all weights.
                local _glabels ""
                foreach lev of local levels {
                    local _glabels `"`_glabels' "`lbl_`lev''""'
                }
                * A dashboard panel is narrow: the long default title would push
                * the plot region aside.
                if "`_panel'" != "" & "`graph_title'" == "IPTW Weight Distribution (Multi-Group)" {
                    local graph_title "IPTW Weight Distribution"
                }
                _psdash_weights_graph, wvar(`wvar') treatment(`treatment') ///
                    touse(`touse') levels(`levels') labels(`_glabels') ///
                    maxwt(`max_wt') minwt(`min_wt') p99(`p99') exthi(`exthi') ///
                    n(`N') name(`name') xtitle(`"`weight_xtitle'"') ///
                    title(`"`graph_title'"') xlabel(`xlabel') ///
                    scheme(`scheme') graphoptions(`graphoptions') `_panel'
                local _wg_note `"`r(axis_note)'"'

                if "`saving'" != "" {
                    _psdash_graph_export, saving("`saving'")
                }
            }
            if `"`_wg_note'"' != "" display as text `"`_wg_note'"'
        }
        local graph_rc = _rc
        if `graph_rc' {
            local _psdash_side_rc = `graph_rc'
        }
    }

    * EXPORT TO EXCEL (multi-group, O1)
    * v1.9.2: the table export does not depend on the graph: a failed
    * saving() no longer skips xlsx(); the first failing rc is still returned.
    if "`xlsx'" != "" {
        capture noisily {
            local _xk `""Treatment" "Groups (K)" "Total N" "Mean weight" "SD weight" "Min weight" "Max weight" "CV" "ESS" "ESS % of N""'
            local _xv `""`treatment'" "`K'" "`N'" "`=string(`mean_wt',"%8.4f")'" "`=string(`sd_wt',"%8.4f")'" "`=string(`min_wt',"%8.4f")'" "`=string(`max_wt',"%8.4f")'" "`=string(`cv',"%6.3f")'" "`=string(`ess',"%8.1f")'" "`=string(`ess_pct',"%5.1f")'""'
            foreach lev of local levels {
                local _xk `"`_xk' "N (group `lev')" "ESS % (group `lev')""'
                local _xv `"`_xv' "`n_group_`lev''" "`=string(`ess_pct_`lev'',"%5.1f")'""'
            }
            local _xk `"`_xk' "Weights > extreme (N)" "Weights > extreme (%)" "Weights > very-extreme (N)""'
            local _xv `"`_xv' "`n_extreme'" "`=string(`pct_extreme',"%5.2f")'" "`n_very_extreme'""'
            _psdash_export_kv, xlsx("`xlsx'") sheet("`macval(sheet)'") ///
                title("Weight Diagnostics (Multi-Group)") keys(`_xk') vals(`_xv')
            noisily display as text _n "Weights table exported to: " as result "`xlsx'"
        }
        local xlsx_rc = _rc
        if `xlsx_rc' & `_psdash_side_rc' == 0 local _psdash_side_rc = `xlsx_rc'
    }

    local _psdash_return_mode "multigroup"

    } // end multi-group path

    }
    local rc = _rc
    foreach _g in S_1 S_2 S_3 S_4 T_gm_fix_span {
        global `_g' : copy local _saved_`_g'
    }
    * Only the detector can identify the columns this invocation created.
    foreach _v of local _psd_owned_ps {
        capture drop `_v'
    }
    set varabbrev `_vao'
    if `rc' == 0 & "`_psdash_return_mode'" != "" {
        if `_psdash_side_rc' {
            local rc = `_psdash_side_rc'
        }
        return clear
        if "`_psdash_return_mode'" == "binary" {
            if "`generate'" != "" {
                return scalar new_mean = `new_mean'
                return scalar new_sd = `new_sd'
                return scalar new_min = `new_min'
                return scalar new_max = `new_max'
                return scalar new_cv = `new_cv'
                return scalar new_ess = `new_ess'
                return scalar new_ess_pct = `new_ess_pct'
                return local generate "`generate'"
            }
            return scalar N = `N'
            return scalar N_treated = `n_treated'
            return scalar N_control = `n_control'
            return scalar mean_wt = `mean_wt'
            return scalar sd_wt = `sd_wt'
            return scalar min_wt = `min_wt'
            return scalar max_wt = `max_wt'
            return scalar cv = `cv'
            return scalar ess = `ess'
            return scalar ess_pct = `ess_pct'
            return scalar ess_treated = `ess_t'
            return scalar ess_control = `ess_c'
            return scalar ess_pct_treated = `ess_pct_t'
            return scalar ess_pct_control = `ess_pct_c'
            return scalar n_extreme = `n_extreme'
            return scalar n_very_extreme = `n_very_extreme'
            return scalar pct_extreme = `pct_extreme'
            return scalar max_ratio = `max_ratio'
            return scalar extreme_hi = `exthi'
            return scalar extreme_vhi = `extvhi'
            return scalar p1 = `p1'
            return scalar p5 = `p5'
            return scalar p95 = `p95'
            return scalar p99 = `p99'
            if "`psvar'" != "" {
                return scalar n_ps_boundary = `n_ps_boundary'
                return scalar n_ps_near_boundary = `n_ps_near'
            }
            * RB-09: exclusion ledger for undefined/dropped weights.
            return scalar n_wt_undefined = `n_wt_undefined'
            return scalar n_wt_dropped = `n_wt_dropped'
            if "`wvar_auto'" == "1" {
                return local wvar "auto-generated"
            }
            else {
                return local wvar "`wvar'"
            }
            return local treatment "`treatment'"
            return local estimand "`estimand'"
            return local source "`source'"
            if "`iivw_component'" != "" {
                return local iivwcomponent "`iivw_component'"
            }
        }
        else if "`_psdash_return_mode'" == "multigroup" {
            if "`generate'" != "" {
                return scalar new_mean = `new_mean'
                return scalar new_sd = `new_sd'
                return scalar new_min = `new_min'
                return scalar new_max = `new_max'
                return scalar new_cv = `new_cv'
                return scalar new_ess = `new_ess'
                return scalar new_ess_pct = `new_ess_pct'
                return local generate "`generate'"
            }
            return scalar N = `N'
            return scalar K = `K'
            foreach lev of local levels {
                return scalar N_group_`lev' = `n_group_`lev''
                return scalar ess_group_`lev' = `ess_`lev''
                return scalar ess_pct_group_`lev' = `ess_pct_`lev''
            }
            return scalar mean_wt = `mean_wt'
            return scalar sd_wt = `sd_wt'
            return scalar min_wt = `min_wt'
            return scalar max_wt = `max_wt'
            return scalar cv = `cv'
            return scalar ess = `ess'
            return scalar ess_pct = `ess_pct'
            return scalar n_extreme = `n_extreme'
            return scalar n_very_extreme = `n_very_extreme'
            return scalar pct_extreme = `pct_extreme'
            return scalar max_ratio = `max_ratio'
            return scalar extreme_hi = `exthi'
            return scalar extreme_vhi = `extvhi'
            return scalar p1 = `p1'
            return scalar p5 = `p5'
            return scalar p95 = `p95'
            return scalar p99 = `p99'
            return scalar n_wt_undefined = `n_wt_undefined'
            return scalar n_wt_dropped = `n_wt_dropped'
            if `_ps_checked' {
                return scalar n_ps_boundary = `n_ps_boundary'
                return scalar n_ps_near_boundary = `n_ps_near'
            }
            return local treatment "`treatment'"
            return local estimand "`estimand'"
            return local source "`source'"
            if "`iivw_component'" != "" {
                return local iivwcomponent "`iivw_component'"
            }
            return local levels "`levels'"
            return local reference "`mg_reference'"
            if "`wvar_auto'" == "1" {
                return local wvar "auto-generated"
            }
            else {
                return local wvar "`wvar'"
            }
        }
        * RB-01 unified findings surface (both modes)
        if "`_weights_nfind'" == "" local _weights_nfind = 0
        return scalar n_warnings = `_weights_nfind'
        return local warnings `"`_weights_findings'"'

        * RB-05 estimation-sample exclusion ledger (teffects only)
        if "`n_excluded'" != "" {
            return scalar n_excluded = `n_excluded'
            return scalar n_estimation = `n_estimation'
        }
    }
    if `rc' exit `rc'

end

* File-private helper (called only from psdash_weights, same file): the weight
* distribution graph for binary (levels 1 0) and multi-group data. Each arm's
* bars are its within-arm fraction over ALL of that arm's weights: when the
* displayed range omits a far tail, the kept bars sum to (kept / arm N), never
* to 1, so a clipped arm is not inflated. Bins keep the twoway histogram rule:
* width(bw) starting at the arm's smallest displayed weight.
capture program drop _psdash_weights_graph
program define _psdash_weights_graph, rclass
    version 16.0
    local _vao = c(varabbrev)
    set varabbrev off
    capture noisily {
        syntax , WVAR(varname numeric) TREATment(varname numeric) ///
            TOUSE(varname) LEVELS(numlist) LABELS(string asis) ///
            MAXwt(real) MINwt(real) P99(real) EXTHI(real) N(integer) ///
            NAME(string) XTItle(string) TItle(string) ///
            [XLABel(numlist) SCHeme(string) GRAPHOPTions(string asis) _PANEL]

        local graph_note ""
        local axis_note ""
        local xscale_opt ""
        local graph_max = `maxwt'
        local xupper = .
        * xscale() (minimum abbreviation xsc) in graphoptions() hands the whole
        * axis to the user: nothing is cut and no range is imposed.
        local user_axis = regexm(lower(`"`graphoptions'"'), "(^|[^a-z0-9_])xsc(a|al|ale)?[ ]*[(]")
        local user_xlabel = ("`xlabel'" != "")
        local graph_cap = .
        * v1.9.2: with a user xscale() and no xlabel(), no cap, labels or range
        * are injected either (they used to override a log or wider axis).
        if !`user_xlabel' & !`user_axis' {
            local graph_cap = `maxwt'
            local tail_threshold = max(`p99', `exthi')
            if `maxwt' > 1.5 * `tail_threshold' local graph_cap = `tail_threshold'
        }
        else if !`user_axis' {
            * A user xlabel() sets the displayed upper limit.
            foreach xv of local xlabel {
                if `xupper' >= . | `xv' > `xupper' local xupper = `xv'
            }
        }

        * An arm with no weight inside the displayed range would vanish from
        * the graph; then the axis is not limited (default axis: the nice cap
        * is recomputed over every weight).
        local _pass = 1
        while `_pass' <= 2 {
            if !`user_xlabel' & !`user_axis' {
                local raw_step = `graph_cap' / 5
                if `raw_step' <= 0 local raw_step = 1
                local magnitude = 10^floor(log10(`raw_step'))
                local normalized = `raw_step' / `magnitude'
                if `normalized' <= 1 local nice_step = 1
                else if `normalized' <= 2 local nice_step = 2
                else if `normalized' <= 2.5 local nice_step = 2.5
                else if `normalized' <= 5 local nice_step = 5
                else local nice_step = 10
                local xstep = `nice_step' * `magnitude'
                local xupper = ceil(`graph_cap' / `xstep') * `xstep'
                local xlabel "0(`xstep')`xupper'"
                local xscale_opt "xscale(range(0 `xupper'))"
                local graph_max = `xupper'
            }
            else if `xupper' < . {
                local graph_max = min(`xupper', `maxwt')
            }
            local clip = 0
            local empty_lab ""
            if `xupper' < . & !`user_axis' {
                quietly count if `touse' & `wvar' > `xupper'
                local n_graph_clipped = r(N)
                if `n_graph_clipped' > 0 {
                    local clip = 1
                    local _labs `"`labels'"'
                    foreach lev of local levels {
                        gettoken _lab _labs : _labs
                        quietly count if `touse' & `treatment' == `lev' & `wvar' <= `xupper'
                        if r(N) == 0 & `clip' {
                            local clip = 0
                            local empty_lab `"`_lab'"'
                        }
                    }
                }
            }
            if `clip' | `"`empty_lab'"' == "" continue, break
            local xupper_label : display %8.3g `xupper'
            local xupper_label = strtrim("`xupper_label'")
            local axis_note `"note: no `empty_lab' weight is at or below `xupper_label'; the weight axis shows every weight"'
            if `user_xlabel' {
                local xupper = .
                local graph_max = `maxwt'
                continue, break
            }
            local graph_cap = `maxwt'
            local ++_pass
        }

        if `clip' {
            local weight_word = cond(`n_graph_clipped' == 1, "weight", "weights")
            local xupper_label : display %8.3g `xupper'
            local xupper_label = strtrim("`xupper_label'")
            local max_label : display %8.3g `maxwt'
            local max_label = strtrim("`max_label'")
            local graph_note `"`n_graph_clipped' `weight_word' above `xupper_label' omitted; maximum = `max_label'"'
        }

        local w_start = `minwt'
        if `graph_max' <= `minwt' | `maxwt' == `minwt' {
            local bw = cond(`minwt' > 0, `minwt' * 0.1, 0.1)
            local w_start = `minwt' - `bw' / 2
            if !`user_xlabel' & !`user_axis' & `xupper' < `minwt' + `bw' / 2 {
                local xupper = `xupper' + `xstep'
                local xlabel "0(`xstep')`xupper'"
                local xscale_opt "xscale(range(0 `xupper'))"
            }
        }
        else {
            local bw = (`graph_max' - `minwt') / min(20, ceil(sqrt(`n')))
            if `bw' <= 0 local bw = 1
        }

        * Bars: frequency within the displayed range / ALL weights of the arm.
        local plot_cmd ""
        local legend_order ""
        local gnum = 0
        local x_lo = .
        local x_hi = .
        local h_max = 0
        local _labs `"`labels'"'
        * Series colours follow the active scheme in the order _psdash_pstyles
        * returns: p1, p2, p3, ...; in sequential schemes, where p2 sits next to
        * p1, the order is p1, p6, p2, p3, ... See psdash.sthlp.
        _psdash_pstyles, scheme(`scheme') graphopts(`graphoptions')
        local _pso "`s(order)'"
        foreach lev of local levels {
            local ++gnum
            gettoken _lab _labs : _labs
            local pst : word `=mod(`gnum' - 1, 15) + 1' of `_pso'
            quietly count if `touse' & `treatment' == `lev'
            local arm_n = r(N)
            local _gif ""
            if `clip' local _gif "& `wvar' <= `xupper'"
            tempvar h`gnum' x`gnum'
            quietly twoway__histogram_gen `wvar' if `touse' & `treatment' == `lev' `_gif', ///
                frequency start(`w_start') width(`bw') generate(`h`gnum'' `x`gnum'')
            quietly replace `h`gnum'' = . if `h`gnum'' == 0
            quietly replace `x`gnum'' = . if missing(`h`gnum'')
            quietly replace `h`gnum'' = `h`gnum'' / `arm_n'
            quietly summarize `x`gnum'', meanonly
            if r(N) > 0 {
                local x_lo = min(`x_lo', r(min) - `bw' / 2)
                local x_hi = cond(`x_hi' >= ., r(max) + `bw' / 2, max(`x_hi', r(max) + `bw' / 2))
            }
            quietly summarize `h`gnum'', meanonly
            if r(N) > 0 local h_max = max(`h_max', r(max))
            local plot_cmd `"`plot_cmd' (bar `h`gnum'' `x`gnum'', barwidth(`bw') pstyle(p`pst') fcolor(%50) lwidth(vthin))"'
            local legend_order `"`legend_order' `gnum' `"`_lab'"'"'
        }

        * Displayed x range: bar edges, labels, and the default 0 origin. The
        * dashed weight = 1 line (and its note) only when 1 is inside it.
        local ax_lo = `x_lo'
        local ax_hi = `x_hi'
        if "`xlabel'" != "" {
            foreach v of numlist `xlabel' {
                local ax_lo = min(`ax_lo', `v')
                local ax_hi = max(`ax_hi', `v')
            }
        }
        local one_shown = (`user_axis' | (`ax_lo' <= 1 & `ax_hi' >= 1))
        local xline_opt ""
        local note_lines ""
        if `one_shown' {
            local xline_opt "xline(1, lcolor(gs8) lpattern(dash))"
            local note_lines `""Dashed line: weight = 1""'
        }
        if `"`graph_note'"' != "" local note_lines `"`note_lines' "`graph_note'""'
        local note_opt ""
        if `"`note_lines'"' != "" {
            if "`_panel'" != "" local note_opt `"note(`note_lines', size(small))"'
            else local note_opt `"note(`note_lines')"'
        }
        if !`user_axis' & "`xscale_opt'" == "" & `x_lo' < . {
            local xscale_opt "xscale(range(`x_lo' `x_hi'))"
        }
        else if !`user_axis' & `x_lo' < . {
            local xscale_opt "xscale(range(0 `xupper' `x_lo' `x_hi'))"
        }

        * A 2x2 dashboard panel (psdash combined) fixes the text sizes the
        * white_tableau scheme uses, so a scheme with larger defaults
        * (s2color, s1mono) cannot push the legend or axis titles past the cell.
        local lsz ""
        local tsz ""
        * y labels: 0 to the tallest bar on a round step, at most 4
        * intervals (fractions print compactly: 0 .2 .4 ...).
        if `h_max' <= 0 local h_max = 1
        local raw_step = `h_max' / 4
        local magnitude = 10^floor(log10(`raw_step'))
        local normalized = `raw_step' / `magnitude'
        if `normalized' <= 1 local nice_step = 1
        else if `normalized' <= 2 local nice_step = 2
        else if `normalized' <= 2.5 local nice_step = 2.5
        else if `normalized' <= 5 local nice_step = 5
        else local nice_step = 10
        local y_step = `nice_step' * `magnitude'
        local y_top = ceil(`h_max' / `y_step' - 1e-9) * `y_step'
        local y_lab ""
        forvalues k = 0/`=round(`y_top' / `y_step')' {
            local y_lab "`y_lab' `=strtrim(string(`k' * `y_step', "%12.8g"))'"
        }
        local y_lab = strtrim("`y_lab'")
        local ylab "ylabel(`y_lab', angle(horizontal))"
        local legend_opt "rows(1) position(6)"
        if "`_panel'" != "" {
            local lsz ", labsize(small)"
            local tsz ", size(small)"
            local ylab "ylabel(`y_lab', angle(horizontal) labsize(small))"
            local legend_opt "rows(1) position(6) size(small) symxsize(5) keygap(vsmall) colgap(small)"
            * long arm labels wrap the panel legend onto two rows
            local leg_chars = 0
            foreach _lab of local labels {
                local leg_chars = `leg_chars' + ustrlen(`"`_lab'"') + 4
            }
            if `leg_chars' > 40 local legend_opt = subinstr("`legend_opt'", "rows(1)", "rows(2)", 1)
        }
        local scheme_opt ""
        if "`scheme'" != "" local scheme_opt "scheme(`scheme')"
        local xlabel_opt ""
        if "`xlabel'" != "" local xlabel_opt "xlabel(`xlabel'`lsz')"
        else if "`_panel'" != "" local xlabel_opt "xlabel(`lsz')"

        noisily twoway `plot_cmd', ///
            legend(order(`legend_order') `legend_opt') ///
            xtitle(`"`xtitle'"'`tsz') ///
            ytitle("Fraction"`tsz') ///
            `ylab' ///
            title(`"`macval(title)'"') ///
            `xlabel_opt' ///
            `xscale_opt' `note_opt' ///
            `xline_opt' ///
            name(`name', replace) ///
            `scheme_opt' `graphoptions'
        return local axis_note `"`axis_note'"'
    }
    local rc = _rc
    set varabbrev `_vao'
    if `rc' exit `rc'
end
