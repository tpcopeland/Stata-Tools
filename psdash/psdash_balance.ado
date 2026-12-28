*! psdash_balance Version 1.9.8  2026/12/28
*! Covariate balance diagnostics with standardized mean differences
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass
*! Adapted from: balancetab v1.1.3

/*
DESCRIPTION:
    Calculates and displays covariate balance diagnostics for propensity score
    analysis. Computes standardized mean differences (SMD) before and after
    weighting, generates Love plots, and exports balance tables.

    Supports binary (0/1) and multi-group (K >= 2) treatments. For multi-group,
    balance is assessed pairwise: each non-reference group vs the reference group.

SYNTAX:
    psdash balance [treatment] [psvar] [if] [in] , [options]

    Treatment and PS can be auto-detected from teffects/logit/probit context.

Options:
    covariates(varlist) - Covariates to assess balance for (auto-detected if omitted)
    wvar(varname)       - Weight variable (auto-generated from PS if omitted)
    matched             - Indicates data has been matched
    threshold(real)     - SMD threshold for imbalance (default: 0.1)
    nowvar              - Skip weight auto-generation from PS
    reference(string)   - Reference group for multi-group (default: lowest level)
    xlsx(string)        - Export balance table to Excel
    sheet(string)       - Excel sheet name (default: "Balance")
    loveplot            - Generate Love plot (rows use variable labels)
    nograph             - Suppress all balance graphs
    varnames            - Label plot rows with variable names
    saving(string)      - Save Love plot to file
    scheme(string)      - Graph scheme
    graphoptions(string)- Additional twoway options for Love plot
    format(string)      - Display format for SMD (default: %6.3f)
    title(string)       - Title for output/plot
    name(string)        - Graph name (default: psdash_balance)

STORED RESULTS (binary):
    r(N)            - Total number of observations
    r(N_treated)    - Number in treatment group
    r(N_control)    - Number in control group
    r(max_smd_raw)  - Maximum SMD before adjustment
    r(max_smd_adj)  - Maximum SMD after adjustment (wvar only)
    r(n_imbalanced) - Number of covariates exceeding threshold
    r(threshold)    - Threshold used
    r(balance)      - Matrix of balance statistics
    r(treatment)    - Treatment variable name
    r(varlist)      - Covariates assessed
    r(wvar)         - Weight variable (if specified; "auto-generated" if temporary)

STORED RESULTS (multi-group, additional/changed):
    r(K)                - Number of treatment groups
    r(N_group_<lev>)    - Per-group N
    r(levels)           - Space-separated list of treatment levels
    r(reference)        - Reference group level
*/

program define psdash_balance, rclass
    version 16.0
    local _vao = c(varabbrev)
    set varabbrev off
    local _psd_owned_ps ""
    * Stata's graph, density and ROC commands write legacy globals.
    foreach _g in S_1 S_2 S_3 S_4 T_gm_fix_span {
        local _saved_`_g' : copy global `_g'
    }
    local _psdash_side_rc = 0
    local _psdash_return_mode ""

    capture noisily {
    _psdash_check_tempvars

    * SYNTAX PARSING
    syntax [anything] [if] [in], ///
        [COVariates(varlist numeric fv) ///
         Wvar(varname) ///
         MATCHed ///
         THReshold(string) ///
         NOWvar ///
         NOWeights ///
         REFerence(string) ///
         xlsx(string) ///
         sheet(string) ///
         LOVEplot ///
         NOGRaph ///
         VARNames ///
         SAVing(string) ///
         SCHeme(string) ///
         GRAPHOPTions(string asis) ///
         Format(string) ///
         TItle(string) ///
         name(string) ///
         KS ///
         ESTImand(string) ///
         SMDMatrix(name) ///
         STRATegies(string) ///
         DISTribution(varlist numeric) ///
         VRBounds(string) ///
         PSVars(varlist numeric) ///
         _PANEL]
    * syntax real rounds some thresholds to a different double. Keep the
    * validated literal for every comparison and for r(threshold).
    if `"`threshold'"' == "" local threshold "0.1"
    capture confirm number `threshold'
    if _rc {
        display as error "threshold() must be a positive number"
        exit 198
    }
    if missing(`threshold') | `threshold' <= 0 {
        display as error "threshold() must be positive"
        exit 198
    }

    * v1.9.2: estimand() is case-insensitive. Lowercase once here so every
    * downstream comparison (weight formula, stabilize guard) sees one form;
    * estimand(ATT) used to reach a 2000 on binary data and bypass the
    * multi-group stabilize guard.
    local estimand = strlower(strtrim(`"`estimand'"'))
    if `"`macval(sheet)'"' != "" _psdash_validate_sheet, sheet(`"`macval(sheet)'"')

    * _panel (undocumented, set by psdash combined): the graph is drawn as a
    * 2x2 dashboard panel, which fixes text sizes and keeps scale 1.
    local _axpanel = cond("`_panel'" != "", "panel", "")
    * Panel text sizes: those of the white_tableau scheme, so a scheme with
    * larger defaults (s2color, s1mono) cannot push the legend past the cell.
    local _plgsz ""
    local _pxlsz ""
    local _ptsz ""
    if "`_panel'" != "" {
        local _plgsz "size(small) symxsize(5) keygap(vsmall) colgap(small)"
        local _pxlsz ", labsize(small)"
        local _ptsz ", size(small)"
    }
    * A user ysize()/aspectratio() (minimum abbreviations ysiz, aspect) in
    * graphoptions() keeps the user's graph shape.
    local _usershape_re "(^|[^a-z0-9_])(ysiz(e)?|aspect(r|ra|rat|rati|ratio)?)[ ]*[(]"


    if "`noweights'" != "" {
        local nowvar "nowvar"
    }

    * nograph: tables and returns only. Graph requests are dropped with a note,
    * as psdash weights does for graph options given without graph.
    if "`nograph'" != "" {
        if "`loveplot'" != "" display as text "note: loveplot ignored with nograph"
        if "`strategies'" != "" display as text "note: strategies() ignored with nograph"
        if "`distribution'" != "" display as text "note: distribution() ignored with nograph"
        if `"`saving'"' != "" display as text "note: saving() ignored with nograph"
        local loveplot ""
        local strategies ""
        local distribution ""
        local saving ""
    }

    * Variance-ratio imbalance bounds (default [0.5, 2.0]); configurable via vrbounds()
    local vrlo 0.5
    local vrhi 2
    if `"`vrbounds'"' != "" {
        * numlist expands sequences, but rounds some decimal bounds when
        * returning the expanded list. Keep two explicit numbers verbatim.
        local _literal = (`: word count `vrbounds'' == 2)
        foreach _vb of local vrbounds {
            capture confirm number `_vb'
            if _rc local _literal = 0
        }
        if !`_literal' {
            capture numlist `"`vrbounds'"', min(2) max(2) range(>0) ascending
            if _rc {
                display as error "vrbounds() requires two increasing positive numbers"
                exit 198
            }
            local vrbounds "`r(numlist)'"
        }
        gettoken vrlo vrhi : vrbounds
        local vrhi = strtrim("`vrhi'")
        if missing(`vrlo', `vrhi') | `vrlo' <= 0 | `vrlo' >= `vrhi' {
            display as error "vrbounds() requires two increasing positive numbers"
            exit 198
        }
    }
    * Display text for the bounds: every significant digit the user gave (0.45
    * is not shown as 0.5), at least one decimal, a leading zero.
    local _vrb ""
    foreach _vb in `vrlo' `vrhi' {
        local _vbs = strtrim(string(`_vb', "%12.0g"))
        if real("`_vbs'") != `_vb' local _vbs "`_vb'"
        if !strpos("`_vbs'", ".") & !strpos("`_vbs'", "e") local _vbs "`_vbs'.0"
        if substr("`_vbs'", 1, 1) == "." local _vbs "0`_vbs'"
        local _vrb = cond("`_vrb'" == "", "[`_vbs'", "`_vrb', `_vbs']")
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
    * For balance, user may provide treatment + wvar (or nowvar) without a PS
    * variable. The detect helper requires psvar for manual mode, so handle
    * the treatment-only case ourselves before falling through to detect.
    local _manual_mg = 0
    local _n_pos_args : word count `anything'
    * matched, like nowvar, needs no propensity score: a treatment-only call
    * names its whole design and must not fall through to auto-detection.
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
    if `_n_pos_args' == 1 & !`_one_is_ps' & ("`wvar'" != "" | "`nowvar'" != "" | "`matched'" != "") {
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

    local psvars_opt ""
    if "`psvars'" != "" {
        local psvars_opt "psvars(`psvars')"
    }

    if !`_manual_mg' {
        _psdash_detect `anything' , covariates(`covariates') wvar(`wvar') ///
            samplevar(`touse') estimand(`estimand') ///
            psout(`ps_auto') wout(`wt_auto') getwvar ///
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

    * Use detected covariates if not explicitly provided
    if "`covariates'" == "" & "`_psd_covariates'" != "" {
        local covariates "`_psd_covariates'"
    }

    * Use detected weights if not explicitly provided and not suppressed
    if "`wvar'" == "" & "`_psd_wvar'" != "" & "`nowvar'" == "" & "`matched'" == "" {
        local wvar "`_psd_wvar'"
        local wvar_auto "`_psd_wvar_auto'"
    }

    * Preserve the raw specification until treatment, PS, and weights have defined
    * the final diagnostic sample. Expanding earlier can retain a factor level that
    * exists only among observations later excluded for missing PS/weight.
    local covariates_spec "`covariates'"
    local _cov_labels ""
    local _cov_basevars ""
    local n_wt_undefined = 0
    local n_wt_dropped = 0
    local n_ps_dropped = 0

    tempname _verdict_smd max_smd_adj max_smd_raw smd_adj smd_adj_v
    tempname smd_check smd_raw smd_raw_v max_vr_raw max_vr_adj
    * BRANCH: BINARY vs MULTI-GROUP
    if "`multigroup'" == "0" {
    * BINARY PATH (unchanged from v1.1.9)

    * Auto-generate IPTW weights from PS if no weights available
    if "`wvar'" == "" & "`psvar'" != "" & "`nowvar'" == "" & "`matched'" == "" {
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

    * Restrict PS diagnostics to the nonmissing PS sample before marking out
    * auto-generated weights; boundary PS values can make weights missing.
    markout `touse' `treatment'
    * RB-09: a supplied weight is not derived from the PS, so a row lost only
    * to a missing PS is a dropped weight; it enters the n_wt_dropped ledger.
    if "`psvar'" != "" {
        if "`wvar'" != "" & "`wvar_auto'" != "1" {
            quietly count if `touse' & missing(`psvar')
            local n_ps_dropped = r(N)
        }
        markout `touse' `psvar'
    }

    * Positivity warnings (when PS is available)
    local n_ps_boundary = 0
    local n_ps_near = 0
    if "`psvar'" != "" {
        _psdash_pscheck `psvar' if `touse', nowarn
        local n_ps_boundary = r(n_ps_boundary)
        local n_ps_near = r(n_ps_near)
    }

    * Auto-generated inverse-probability weights are undefined for the
    * treatment/PS boundary combinations excluded by the formulas above.
    * Reject rather than silently mark those rows out and diagnose a different
    * sample.
    if "`wvar_auto'" == "1" {
        quietly count if `touse' & missing(`wvar') & ///
            (`psvar' == 0 | `psvar' == 1)
        local n_wt_undefined = r(N)
        if `n_wt_undefined' > 0 {
            display as error "`n_wt_undefined' observation(s) have an undefined propensity-based weight"
            display as error "  because the propensity score is at an exact 0 or 1 boundary."
            display as error "  Trim the boundary observations or supply valid weights explicitly;"
            display as error "  balance diagnostics cannot silently change the analysis sample."
            exit 459
        }
        * A positive propensity can overflow when inverted. The score is
        * observed, so excluding the row would silently change the sample.
        quietly count if `touse' & missing(`wvar')
        if r(N) > 0 {
            display as error "`r(N)' automatic weight(s) are missing despite nonmissing propensity scores"
            display as error "  check for very small probabilities or supply valid weights explicitly"
            exit 459
        }
    }

    if "`wvar'" != "" {
        if "`wvar_auto'" != "1" {
            quietly count if `touse' & missing(`wvar')
            local n_wt_dropped = r(N)
        }
        markout `touse' `wvar'
    }
    * n_wt_dropped is the whole supplied-weight exclusion ledger: missing
    * weight (n_wt_dropped - n_ps_dropped) plus missing PS (n_ps_dropped).
    local n_wt_dropped = `n_wt_dropped' + `n_ps_dropped'

    * Covariates are required for balance assessment
    if "`covariates'" == "" {
        display as error "covariates() required for balance assessment"
        display as error "  specify covariates or run after an estimation command"
        exit 198
    }

    * RB-03/RB-19: materialize the exact fitted design on the final sample.
    _psdash_expand_fv `covariates_spec', touse(`touse')
    local _cov_labels `"`r(labels)'"'
    local _cov_keepidx "`r(keepidx)'"
    local _cov_nall = r(nall)
    local _cov_basevars "`r(basevars)'"
    fvrevar `covariates_spec' if `touse'
    local _allvars "`r(varlist)'"
    local _nfv : word count `_allvars'
    if `_nfv' != `_cov_nall' {
        display as error ///
            "psdash: factor-variable design for covariates(`covariates_spec') could not be reconstructed exactly"
        exit 459
    }
    local _cov_vars ""
    foreach _p of local _cov_keepidx {
        local _cov_vars "`_cov_vars' `: word `_p' of `_allvars''"
    }
    local covariates = strtrim("`_cov_vars'")

    quietly count if `touse'
    if r(N) == 0 {
        display as error "no observations"
        exit 2000
    }
    local N = r(N)

    * Use covariates as the working varlist
    local varlist "`covariates'"

    * VALIDATE INPUTS (binary)
    * Check wvar and matched are mutually exclusive
    if "`wvar'" != "" & "`matched'" != "" {
        display as error "wvar() and matched are mutually exclusive"
        exit 198
    }

    * Validate treatment is binary
    capture assert inlist(`treatment', 0, 1) if `touse'
    if _rc {
        display as error "treatment must be binary (0/1)"
        exit 198
    }

    * Check for variation in treatment
    quietly tab `treatment' if `touse'
    if r(r) != 2 {
        display as error "treatment must have exactly 2 levels"
        exit 198
    }

    * Validate weights if specified
    if "`wvar'" != "" {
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
    }

    * Validate Excel options
    if "`xlsx'" != "" {
        _psdash_validate_path, path(`"`xlsx'"') option(xlsx) extension(xlsx)
    }

    * Validate strategies()/distribution() (F2/F1, binary path)
    local strategies = lower(strtrim("`strategies'"))
    local _strat_fitwexp ""
    if "`strategies'" != "" {
        if "`psvar'" == "" {
            display as error "strategies() requires a propensity score variable"
            exit 198
        }
        foreach s of local strategies {
            if !inlist("`s'", "raw", "ate", "att", "atc") {
                display as error "strategies() must be a subset of: raw ate att atc"
                exit 198
            }
        }
        local strategies : list uniq strategies
        * Fold sampling weights from auto-detected teffects/logit/probit fits
        * into strategies() IPTW weights (refusing fweight, as in support compare).
        if inlist("`source'", "teffects", "estimation") & "`e(wtype)'" != "" {
            local _strat_fitwexp = strtrim(subinstr(`"`e(wexp)'"', "=", "", 1))
            if !inlist("`e(wtype)'", "pweight", "iweight") {
                display as error "`e(cmd)' was fitted with [`e(wtype)'=`_strat_fitwexp']"
                display as error "  psdash cannot fold a `e(wtype)' into strategies() weights;"
                display as error "  expand the data before fitting the PS model"
                exit 198
            }
        }
    }
    if "`distribution'" != "" {
        foreach dv of local distribution {
            local _dvok : list dv in _cov_basevars
            if !`_dvok' {
                display as error "distribution() variable `dv' is not among the assessed covariates"
                exit 198
            }
        }
        * The figure is named <name>_dist and, with several variables, each
        * panel <name>_dist#. Refuse a name() that cannot carry the suffix
        * before any output, rather than fail after the table.
        local _ndv0 : word count `distribution'
        local _dnm = cond(`"`name'"' == "", "psdash_balance", `"`name'"')
        local _dsfx = cond(`_ndv0' > 1, "_dist`_ndv0'", "_dist")
        if strlen(`"`_dnm'"') + strlen("`_dsfx'") > 32 {
            display as error "name() is too long for distribution(): the graph name `_dnm'`_dsfx' exceeds 32 characters"
            display as error "  use a name() of at most `=32 - strlen("`_dsfx'")' characters"
            exit 198
        }
    }

    * SET DEFAULTS (binary)
    if "`format'" == "" local format "%6.3f"
    capture confirm format `format'
    if _rc {
        display as error "format() must be a valid Stata display format"
        exit 198
    }
    local format_lc = lower("`format'")
    if substr("`format_lc'", 1, 2) == "%t" | regexm("`format_lc'", "s$") {
        display as error "format() must be a numeric display format"
        exit 198
    }
    if `"`macval(sheet)'"' == "" local sheet "Balance"
    local _title_user = (`"`macval(title)'"' != "")
    if `"`macval(title)'"' == "" local title "Covariate Balance Assessment"
    if "`name'" == "" local name "psdash_balance"
    local _graphopts0 "`graphoptions'"

    * Count covariates
    local nvars : word count `varlist'

    * Determine if we have weighted adjustment (two-column display)
    local has_adj = ("`wvar'" != "")

    local wvar_opt ""
    if "`wvar'" != "" local wvar_opt "wvar(`wvar')"
    _psdash_balance_binary `varlist', treatment(`treatment') samplevar(`touse') ///
        threshold(`threshold') `wvar_opt' vrlo(`vrlo') vrhi(`vrhi') ///
        labels(`_cov_labels')
    tempname balance_mat
    matrix `balance_mat' = r(balance)
    local n_treated = r(n_treated)
    local n_control = r(n_control)
    scalar `max_smd_raw' = r(max_smd_raw)
    scalar `max_smd_adj' = r(max_smd_adj)
    scalar `max_vr_raw' = r(max_vr_raw)
    scalar `max_vr_adj' = r(max_vr_adj)
    local max_ks_raw = r(max_ks_raw)
    local max_ks_adj = r(max_ks_adj)
    local n_imbalanced = r(n_imbalanced)
    local n_vr_imbalanced = r(n_vr_imbalanced)
    local n_vr_imbalanced_raw = r(n_vr_imbalanced_raw)
    local n_vr_imbalanced_adj = r(n_vr_imbalanced_adj)
    local n_binary_vr = r(n_binary_vr)
    local vr_na_vars "`r(vr_na_vars)'"
    * RB-12: covariates are not marked out of the panel sample, so a covariate
    * with missing values is summarized on fewer observations than the panel N.
    local n_cov_incomplete = r(n_cov_incomplete)
    local n_cov_min = r(n_cov_min)
    local cov_miss_vars `"`r(cov_miss_vars)'"'

    * DISPLAY OUTPUT (binary)
    if "`matched'" != "" {
        local smd_label "SMD (Matched)"
    }
    else {
        local smd_label "SMD Raw"
    }

    mata: st_local("_graph_title", subinstr(subinstr(subinstr(st_local("title"), ///
        char(96), "{c 96}"), char(36), "{c 36}"), char(34), "{c 34}"))
    display as text _n `"`macval(title)'"'
    display as text "Treatment:     " as result "`treatment'"
    display as text "Estimand:      " as result strupper("`estimand'")
    display as text "N (treated):   " as result %10.0fc `n_treated'
    display as text "N (control):   " as result %10.0fc `n_control'
    if "`wvar'" != "" {
        local wvar_label "`wvar'"
        if "`wvar_auto'" == "1" local wvar_label "auto-generated"
        if `"`: char `wvar'[_psdash_label]'"' != "" local wvar_label "auto-generated"
        display as text "Weights:       " as result "`wvar_label'"
    }
    if "`matched'" != "" {
        display as text "Matched:       " as result "Yes"
    }
    if "`source'" != "manual" {
        display as text "Source:        " as result "`source'"
    }
    display as text "Threshold:     " as result %6.3f `threshold'
    display _newline

    * Display balance table header
    local vr_fmt "%6.2f"
    local ks_fmt "%6.3f"
    local show_ks = ("`ks'" != "")
    * The unadjusted SMD column is as wide as its label ("SMD (Matched)").
    local smd_w = max(9, strlen("`smd_label'") + 1)
    local smd_pad = `smd_w' - 9
    if `has_adj' {
        if `show_ks' {
            display as text "{hline 84}"
            display as text %20s "Covariate" " {c |}" ///
                %9s "SMD Raw" %8s "VR Raw" %8s "KS Raw" ///
                %9s "SMD Adj" %8s "VR Adj" %8s "KS Adj" %12s "SMD status"
            display as text "{hline 84}"
        }
        else {
            display as text "{hline 68}"
            display as text %20s "Covariate" " {c |}" ///
                %9s "SMD Raw" %8s "VR Raw" %9s "SMD Adj" %8s "VR Adj" %12s "SMD status"
            display as text "{hline 68}"
        }
    }
    else {
        if `show_ks' {
            display as text "{hline `=59+`smd_pad''}"
            display as text %20s "Covariate" " {c |}" ///
                %`smd_w's "`smd_label'" %8s "VR" %8s "KS" %12s "SMD status"
            display as text "{hline `=59+`smd_pad''}"
        }
        else {
            display as text "{hline `=51+`smd_pad''}"
            display as text %20s "Covariate" " {c |}" ///
                %`smd_w's "`smd_label'" %8s "VR" %12s "SMD status"
            display as text "{hline `=51+`smd_pad''}"
        }
    }

    * Display each covariate
    local i = 1
    foreach var of local varlist {
        scalar `smd_raw' = `balance_mat'[`i', 3]
        local vr_raw_i = `balance_mat'[`i', 4]
        local ks_raw_i = `balance_mat'[`i', 5]

        if `has_adj' {
            scalar `smd_adj' = `balance_mat'[`i', 8]
            local vr_adj_i = `balance_mat'[`i', 9]
            scalar `smd_check' = `smd_adj'
        }
        else {
            scalar `smd_check' = `smd_raw'
        }

        * Determine balance status
        if missing(`smd_check') {
            local status "UNDEFINED"
            local status_color "as error"
        }
        else if abs(`smd_check') <= `threshold' {
            local status "Balanced"
            local status_color "as result"
        }
        else {
            local status "IMBALANCED"
            local status_color "as error"
        }

        local varname = abbrev("`: word `i' of `_cov_labels''", 20)

        * Each cell is formatted, then right-aligned in its header's column
        * with a guaranteed leading blank: the bare value formats (%6.3f) are
        * narrower than the headers and fused adjacent negative values into
        * one token (e.g. "1.04-0.032").
        local c_smd_raw = strtrim(string(`smd_raw', "`format'"))
        local c_vr_raw = strtrim(string(`vr_raw_i', "`vr_fmt'"))
        local c_ks_raw = strtrim(string(`ks_raw_i', "`ks_fmt'"))
        local _w = cond(`has_adj', 9, `smd_w')
        local row_line `"as text %20s "`varname'" " {c |}" as result %`_w's " `c_smd_raw'" %8s " `c_vr_raw'""'
        if `show_ks' local row_line `"`row_line' %8s " `c_ks_raw'""'
        if `has_adj' {
            local c_smd_adj = strtrim(string(`smd_adj', "`format'"))
            local c_vr_adj = strtrim(string(`vr_adj_i', "`vr_fmt'"))
            local row_line `"`row_line' %9s " `c_smd_adj'" %8s " `c_vr_adj'""'
            * The adjusted KS is reported alongside its raw column, so the
            * table carries every value the summary's adjusted maximum reads.
            if `show_ks' {
                local c_ks_adj = strtrim(string(`balance_mat'[`i', 10], "`ks_fmt'"))
                local row_line `"`row_line' %8s " `c_ks_adj'""'
            }
        }
        if "`status'" == "Balanced" {
            display `row_line' as result %12s "`status'"
        }
        else {
            * {err} inside a text-class display obeys quietly; as error would not
            display `row_line' as text _skip(`=12 - length("`status'")') "{err}`status'{txt}"
        }

        local i = `i' + 1
    }

    local _hline_w = cond(`has_adj', cond(`show_ks', 84, 68), cond(`show_ks', 59, 51) + `smd_pad')
    display as text "{hline `_hline_w'}"

    * Summary
    display _newline
    if `has_adj' {
        display as text "Maximum |SMD| (raw):      " as result `format' `max_smd_raw'
        display as text "Maximum |SMD| (adjusted): " as result `format' `max_smd_adj'
        display as text "Maximum VR (raw):         " as result `vr_fmt' `max_vr_raw'
        display as text "Maximum VR (adjusted):    " as result `vr_fmt' `max_vr_adj'
    }
    else if "`matched'" != "" {
        display as text "Maximum |SMD| (matched):  " as result `format' `max_smd_raw'
        display as text "Maximum VR (matched):     " as result `vr_fmt' `max_vr_raw'
    }
    else {
        display as text "Maximum |SMD| (raw):      " as result `format' `max_smd_raw'
        display as text "Maximum VR (raw):         " as result `vr_fmt' `max_vr_raw'
    }
    display as text "Covariates > SMD threshold or undefined:  " as result %3.0f `n_imbalanced' " of " %3.0f `nvars'
    if `n_vr_imbalanced' > 0 {
        display as text "VR outside `_vrb':       " as result %3.0f `n_vr_imbalanced' " of " %3.0f `nvars'
    }
    if `show_ks' {
        display as text "Maximum KS (raw):            " as result `ks_fmt' `max_ks_raw'
        if `has_adj' {
            display as text "Maximum KS (adjusted):       " as result `ks_fmt' `max_ks_adj'
        }
    }
    display as text "{hline `_hline_w'}"
    if "`vr_na_vars'" != "" {
        display as text "Note: Two-level covariates excluded from the VR count: `vr_na_vars'"
    }
    * RB-12: rows computed on different N are not comparable at face value; say so
    * rather than presenting one table as if every row shared the panel N.
    if `n_cov_incomplete' > 0 {
        display as text "Note: `n_cov_incomplete' covariate(s) have missing values in this sample:" ///
            `" `cov_miss_vars'"'
        display as text "      Their rows use available cases (as few as `n_cov_min' of `N' obs), so row Ns differ."
        display as text "      Use {cmd:psdash combined} or an {cmd:if} clause for one complete-case sample."
    }

    * Verdict (RB-01: SMD *and* VR imbalance are findings; ANY finding forces an
    * IMBALANCED verdict and enters r(warnings). KS remains informational -- it
    * has no accepted universal threshold -- pending the RB-08 status rule.)
    if `has_adj' {
        scalar `_verdict_smd' = `max_smd_adj'
    }
    else {
        scalar `_verdict_smd' = `max_smd_raw'
    }
    local _pf ""
    local _pfn = 0
    if `n_ps_boundary' > 0 {
        display as text "{err}Warning: `n_ps_boundary' observation(s) have PS exactly 0 or 1.{txt}"
        local _pf `"`_pf' | `n_ps_boundary' exact-PS-boundary observation(s)"'
        local ++_pfn
    }
    if `n_ps_near' > 0 {
        display as text "Note: `n_ps_near' additional observation(s) have PS < 0.01 or > 0.99."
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
    if `n_imbalanced' > 0 {
        local _pf `"`_pf' | `n_imbalanced' of `nvars' covariate(s) exceed the SMD threshold or have undefined SMD"'
        local ++_pfn
    }
    if `n_vr_imbalanced' > 0 {
        local _pf `"`_pf' | `n_vr_imbalanced' variance-ratio imbalance(s) (max VR = `=string(cond(`has_adj',`max_vr_adj',`max_vr_raw'),"%5.2f")')"'
        local ++_pfn
    }
    local _pf = strtrim("`_pf'")
    if substr("`_pf'", 1, 1) == "|" local _pf = strtrim(substr("`_pf'", 2, .))
    local _balance_findings `"`_pf'"'
    local _balance_nfind = `_pfn'
    if `_pfn' > 0 {
        display as text _n "Balance: " as text "{err}IMBALANCED{txt}" ///
            as text " (" as result %3.0f `_pfn' as text " finding(s); " ///
            as result %3.0f `n_imbalanced' as text " SMD, " ///
            as result %3.0f `n_vr_imbalanced' as text " VR)"
        display as text "  Consider: {cmd:psdash weights, trim(99) generate(w_trim)} or {cmd:psdash support, crump}"
    }
    else {
        if missing(`_verdict_smd') {
            display as text _n "Balance: " as result "Adequate" ///
                as text " (no covariate has a defined SMD)"
        }
        else {
            display as text _n "Balance: " as result "Adequate" ///
                as text " (max |SMD| = " as result `format' `_verdict_smd' as text ")"
        }
    }

    * LOVE PLOT (binary) — standard raw/adjusted; superseded by strategies() overlay
    if "`loveplot'" != "" & "`strategies'" == "" {
        capture noisily {
            quietly {
                * Row labels: variable (and value) labels unless varnames.
                _psdash_term_label `_cov_labels', `varnames'
                forvalues i = 1/`nvars' {
                    local _plab_`i' `"`r(label_`i')'"'
                }
                preserve

                clear
                set obs `nvars'
                gen str244 covariate = ""
                gen double smd_raw = .
                gen double smd_adj = .
                gen order = _n

                local i = 1
                foreach var of local varlist {
                    replace covariate = "`_plab_`i''" in `i'
                    replace smd_raw = `balance_mat'[`i', 3] in `i'
                    if `has_adj' {
                        replace smd_adj = `balance_mat'[`i', 8] in `i'
                    }
                    local i = `i' + 1
                }

                * Sort by absolute raw SMD (most imbalanced at top of plot)
                gen double abs_smd_raw = abs(smd_raw)
                gsort +abs_smd_raw
                replace order = _n

                * Build value labels for Y-axis (drop first to avoid stale entries from prior calls)
                capture label list orderlab
                if !_rc label drop orderlab
                forvalues j = 1/`nvars' {
                    local covname = covariate[`j']
                    label define orderlab `j' "`covname'", add
                }
                label values order orderlab

                * Prepend scheme to graphoptions if specified
                if "`scheme'" != "" {
                    local graphoptions `"scheme(`scheme') `graphoptions'"'
                }

                * x range fitted to the data (0, +/-threshold and every SMD),
                * ticks on a round step, shaded |SMD| < threshold band drawn first
                local _axvars "smd_raw"
                if `has_adj' local _axvars "smd_raw smd_adj"
                * psdash combined draws this graph as a dashboard panel (graph combine
                * ignores a sub-graph's size but honours scale()), so it keeps scale 1
                local _ax_sch `"`scheme'"'
                local _ax_rest `"`graphoptions'"'
                while regexm(`"`_ax_rest'"', "(^|[ ,])sch(e|em|eme)?[(] *([^ )]+) *[)]") {
                    local _ax_sch = regexs(3)
                    local _ax_pos = strpos(`"`_ax_rest'"', regexs(0))
                    local _ax_rest = substr(`"`_ax_rest'"', `_ax_pos' + strlen(regexs(0)), .)
                }
                _psdash_balance_axis `_axvars', threshold(`threshold') nvars(`nvars') scheme(`_ax_sch') `_axpanel'
                local _xlab `"`r(xlabel)'"'
                local _xscl `"`r(xscale)'"'
                local _ysz `"`r(ysize)'"'
                local _gscl `"`r(scale)'"'
                _psdash_balance_band, threshold(`threshold') nvars(`nvars')
                local _band_key `"`r(key)'"'
                label values band_y orderlab

                local plotopts "xline(0, lcolor(gs8) lpattern(solid))"
                local plotopts "`macval(plotopts)' ylabel(1(1)`nvars', valuelabel angle(0) labsize(small)) yscale(range(0.5 `=`nvars'+0.5'))"
                local plotopts `"`macval(plotopts)' xlabel(`_xlab'`_pxlsz') xscale(`_xscl')"'
                local plotopts `"`macval(plotopts)' ytitle("") xtitle("Standardized Mean Difference"`_ptsz')"'
                local plotopts `"`macval(plotopts)' title(`"`_graph_title'"')"'
                if !regexm(lower(`"`graphoptions'"'), "`_usershape_re'") local plotopts "`macval(plotopts)' ysize(`_ysz') scale(`_gscl')"

                local _band_plot "(rarea band_lo band_hi band_y, horizontal fcolor(gs12%45) lwidth(none))"
                _psdash_pstyles, scheme(`scheme') graphopts(`graphoptions')
                local _ps2 : word 2 of `s(order)'
                if `has_adj' {
                    local plotopts `"`macval(plotopts)' legend(order(2 "Unadjusted" 3 "Adjusted" 1 `"`_band_key'"') rows(`=cond("`_panel'" != "", 2, 1)') position(6) `_plgsz')"'
                    noisily twoway `_band_plot' ///
                           (scatter order smd_raw, msymbol(circle) pstyle(p1)) ///
                           (scatter order smd_adj, msymbol(diamond) pstyle(p`_ps2')), ///
                           `macval(plotopts)' `graphoptions' name(`name', replace)
                }
                else {
                    local _raw_leg = cond("`matched'" != "", "Matched", "Unadjusted")
                    local plotopts `"`macval(plotopts)' legend(order(2 "`_raw_leg'" 1 `"`_band_key'"') rows(1) position(6) `_plgsz')"'
                    noisily twoway `_band_plot' ///
                           (scatter order smd_raw, msymbol(circle) pstyle(p1)), ///
                           `macval(plotopts)' `graphoptions' name(`name', replace)
                }

                if "`saving'" != "" {
                    _psdash_graph_export, saving("`saving'")
                }

                restore
            }
        }
        local graph_rc = _rc
        if `graph_rc' {
            capture restore
            local _psdash_side_rc = `graph_rc'
        }
    }

    * MULTI-STRATEGY LOVE PLOT OVERLAY (F2, binary)
    if "`strategies'" != "" & `_psdash_side_rc' == 0 {
        capture noisily {
            local nstrat : word count `strategies'
            tempname smd_strat _bs
            matrix `smd_strat' = J(`nvars', `nstrat', .)
            tempvar wt_s
            local sidx = 0
            local strat_labels ""
            foreach s of local strategies {
                local sidx = `sidx' + 1
                if "`s'" == "raw" {
                    forvalues i = 1/`nvars' {
                        matrix `smd_strat'[`i', `sidx'] = `balance_mat'[`i', 3]
                    }
                    local strat_labels `"`strat_labels' `=`sidx' + 1' "Unadjusted""'
                }
                else {
                    quietly {
                        capture drop `wt_s'
                        gen double `wt_s' = .
                        if "`s'" == "ate" {
                            replace `wt_s' = 1/`psvar' if `treatment'==1 & `psvar'>0 & `touse'
                            replace `wt_s' = 1/(1-`psvar') if `treatment'==0 & `psvar'<1 & `touse'
                        }
                        else if "`s'" == "att" {
                            replace `wt_s' = 1 if `treatment'==1 & `touse'
                            replace `wt_s' = `psvar'/(1-`psvar') if `treatment'==0 & `psvar'<1 & `touse'
                        }
                        else if "`s'" == "atc" {
                            replace `wt_s' = (1-`psvar')/`psvar' if `treatment'==1 & `psvar'>0 & `touse'
                            replace `wt_s' = 1 if `treatment'==0 & `touse'
                        }
                        if "`_strat_fitwexp'" != "" {
                            replace `wt_s' = `wt_s' * (`_strat_fitwexp') if `touse' & !missing(`wt_s')
                        }
                    }
                    * An exact 0/1 PS makes this strategy's weight undefined.
                    * Refuse, as the primary auto-weight path does, rather
                    * than plot an SMD for a silently smaller sample.
                    quietly count if `touse' & missing(`wt_s')
                    if r(N) > 0 {
                        display as error "strategies(`s'): `r(N)' observation(s) have an undefined `=strupper("`s'")' weight"
                        display as error "  because the propensity score is at an exact 0 or 1 boundary."
                        display as error "  Trim the boundary observations or omit `s' from strategies()."
                        exit 459
                    }
                    * An arm whose strategy weights are all zero (every control
                    * PS 0 under ATT, every treated PS 1 under ATC) has no
                    * weighted distribution; refuse as estimand() does.
                    foreach _arm in 1 0 {
                        quietly summarize `wt_s' if `touse' & `treatment' == `_arm', meanonly
                        if r(sum) <= 0 {
                            display as error "strategies(`s'): `=cond(`_arm', "treated", "control")' observations must have positive total weight"
                            display as error "  every `=strupper("`s'")' weight in that arm is zero; omit `s' from strategies()."
                            exit 198
                        }
                    }
                    _psdash_balance_binary `varlist', treatment(`treatment') ///
                        samplevar(`touse') threshold(`threshold') wvar(`wt_s')
                    matrix `_bs' = r(balance)
                    forvalues i = 1/`nvars' {
                        matrix `smd_strat'[`i', `sidx'] = `_bs'[`i', 8]
                    }
                    local slab = strupper("`s'")
                    local strat_labels `"`strat_labels' `=`sidx' + 1' "`slab'""'
                }
            }

            quietly {
                * Row labels: variable (and value) labels unless varnames.
                _psdash_term_label `_cov_labels', `varnames'
                forvalues i = 1/`nvars' {
                    local _plab_`i' `"`r(label_`i')'"'
                }
                preserve
                clear
                set obs `nvars'
                gen str244 covariate = ""
                forvalues s = 1/`nstrat' {
                    gen double smd_`s' = .
                }
                forvalues i = 1/`nvars' {
                    replace covariate = "`_plab_`i''" in `i'
                    forvalues s = 1/`nstrat' {
                        replace smd_`s' = `smd_strat'[`i', `s'] in `i'
                    }
                }
                gen double abs_smd_max = 0
                forvalues s = 1/`nstrat' {
                    replace abs_smd_max = max(abs_smd_max, abs(smd_`s'))
                }
                gen order = _n
                gsort +abs_smd_max
                replace order = _n
                capture label list orderlab
                if !_rc label drop orderlab
                forvalues j = 1/`nvars' {
                    local covname = covariate[`j']
                    label define orderlab `j' "`covname'", add
                }
                label values order orderlab

                local _go "`_graphopts0'"
                if "`scheme'" != "" local _go `"scheme(`scheme') `_go'"'

                * x range fitted to the data (0, +/-threshold and every strategy's SMD)
                local _axvars ""
                forvalues s = 1/`nstrat' {
                    local _axvars "`_axvars' smd_`s'"
                }
                * psdash combined draws this graph as a dashboard panel (graph combine
                * ignores a sub-graph's size but honours scale()), so it keeps scale 1
                local _ax_sch `"`scheme'"'
                local _ax_rest `"`graphoptions'"'
                while regexm(`"`_ax_rest'"', "(^|[ ,])sch(e|em|eme)?[(] *([^ )]+) *[)]") {
                    local _ax_sch = regexs(3)
                    local _ax_pos = strpos(`"`_ax_rest'"', regexs(0))
                    local _ax_rest = substr(`"`_ax_rest'"', `_ax_pos' + strlen(regexs(0)), .)
                }
                _psdash_balance_axis `_axvars', threshold(`threshold') nvars(`nvars') scheme(`_ax_sch') `_axpanel'
                local _xlab `"`r(xlabel)'"'
                local _xscl `"`r(xscale)'"'
                local _ysz `"`r(ysize)'"'
                local _gscl `"`r(scale)'"'
                _psdash_balance_band, threshold(`threshold') nvars(`nvars')
                local _band_key `"`r(key)'"'
                label values band_y orderlab

                * Series colours follow the active scheme in the order _psdash_pstyles
                * returns: p1, p2, p3, ...; in sequential schemes, where p2 sits next to
                * p1, the order is p1, p6, p2, p3, ... See psdash.sthlp.
                _psdash_pstyles, scheme(`scheme') graphopts(`_go')
                local _pso "`s(order)'"
                local symbol_list "circle diamond triangle square plus X smcircle smsquare"
                * Dodge strategies vertically within each covariate row so
                * clustered ATE/ATT/ATC markers remain individually visible.
                local dstep = min(0.16, 0.42 / max(`nstrat' - 1, 1))
                local plot_cmd ""
                forvalues s = 1/`nstrat' {
                    quietly generate double ypos_`s' = order + ((`nstrat' + 1) / 2 - `s') * `dstep'
                    local pst : word `=mod(`s' - 1, 15) + 1' of `_pso'
                    local sym : word `s' of `symbol_list'
                    local plot_cmd `"`plot_cmd' (scatter ypos_`s' smd_`s', msymbol(`sym') pstyle(p`pst'))"'
                }

                local plotopts "xline(0, lcolor(gs8) lpattern(solid))"
                local plotopts "`macval(plotopts)' ylabel(1(1)`nvars', valuelabel angle(0) labsize(small)) yscale(range(0.5 `=`nvars'+0.5'))"
                local plotopts `"`macval(plotopts)' xlabel(`_xlab'`_pxlsz') xscale(`_xscl')"'
                local plotopts `"`macval(plotopts)' ytitle("") xtitle("Standardized Mean Difference"`_ptsz')"'
                local plotopts `"`macval(plotopts)' title(`"`_graph_title'"')"'
                if !regexm(lower(`"`_go'"'), "`_usershape_re'") local plotopts "`macval(plotopts)' ysize(`_ysz') scale(`_gscl')"
                local plotopts `"`macval(plotopts)' legend(order(`strat_labels' 1 `"`_band_key'"') rows(1) position(6) `_plgsz')"'

                noisily twoway (rarea band_lo band_hi band_y, horizontal fcolor(gs12%45) lwidth(none)) ///
                    `plot_cmd', `macval(plotopts)' `_go' name(`name', replace)

                if "`saving'" != "" {
                    _psdash_graph_export, saving("`saving'")
                }
                restore
            }
        }
        local graph_rc = _rc
        if `graph_rc' {
            capture restore
            local _psdash_side_rc = `graph_rc'
        }
    }

    * DISTRIBUTIONAL BALANCE PLOT (F1, binary)
    local _lgname ""
    if "`distribution'" != "" & `_psdash_side_rc' == 0 {
        capture noisily {
            quietly {
                local _other_graph = ("`loveplot'" != "" | "`strategies'" != "")
                local _go "`_graphopts0'"
                if "`scheme'" != "" local _go `"scheme(`scheme') `_go'"'
                _psdash_pstyles, graphopts(`_go')
                local _ps2 : word 2 of `s(order)'
                local _dist_names ""
                local _ndv : word count `distribution'
                local _dk = 0
                foreach dv of local distribution {
                    local _dk = `_dk' + 1
                    local _gname "`name'_dist`_dk'"
                    _psdash_term_label `dv', `varnames'
                    local _dvlab `"`r(label_1)'"'
                    local _dvtitle `"title("`_dvlab'", size(medium))"'
                    * A lone panel is the figure itself: it takes the
                    * figure's name (<name>_dist) and a user title().
                    if `_ndv' == 1 {
                        local _gname "`name'_dist"
                        if `_title_user' local _dvtitle `"title(`"`_graph_title'"', size(medium))"'
                    }
                    * Weighted = solid, full colour, thicker; raw = lighter dashed,
                    * same hue per arm. Several panels share one legend (below);
                    * a lone panel keeps its own.
                    local _plegend "legend(off)"
                    if `has_adj' {
                        if `_ndv' == 1 local _plegend `"legend(order(3 "Treated (weighted)" 4 "Control (weighted)" 1 "Treated (raw)" 2 "Control (raw)") size(small) rows(2) position(6))"'
                        noisily twoway ///
                            (kdensity `dv' if `treatment'==1 & `touse', pstyle(p1) lpattern(dash) lwidth(medium) lcolor(%60)) ///
                            (kdensity `dv' if `treatment'==0 & `touse', pstyle(p`_ps2') lpattern(dash) lwidth(medium) lcolor(%60)) ///
                            (kdensity `dv' [aw=`wvar'] if `treatment'==1 & `touse', pstyle(p1) lpattern(solid) lwidth(medthick)) ///
                            (kdensity `dv' [aw=`wvar'] if `treatment'==0 & `touse', pstyle(p`_ps2') lpattern(solid) lwidth(medthick)), ///
                            `_plegend' ///
                            xtitle("`_dvlab'") ytitle("Density") ylabel(, angle(horizontal)) ///
                            `macval(_dvtitle)' ///
                            name(`_gname', replace) `_go'
                    }
                    else {
                        if `_ndv' == 1 local _plegend `"legend(order(1 "Treated" 2 "Control") size(small) rows(1) position(6))"'
                        noisily twoway ///
                            (kdensity `dv' if `treatment'==1 & `touse', pstyle(p1) lwidth(medthick)) ///
                            (kdensity `dv' if `treatment'==0 & `touse', pstyle(p`_ps2') lwidth(medthick)), ///
                            `_plegend' ///
                            xtitle("`_dvlab'") ytitle("Density") ylabel(, angle(horizontal)) ///
                            `macval(_dvtitle)' ///
                            name(`_gname', replace) `_go'
                    }
                    local _dist_names "`_dist_names' `_gname'"
                }
                local _ndist : word count `_dist_names'
                if `_ndist' > 1 {
                    * One shared legend in a legend-only cell after the panels
                    * A temporary name: `name'_distlegend could exceed 32
                    * characters for a long name(); dropped after combining.
                    tempname _lgname
                    * v1.9.2: the legend cell and the combined figure use the
                    * scheme the panels were drawn in. A scheme() inside
                    * graphoptions() comes last in each panel's twoway, so it
                    * wins over scheme(); before, the legend cell and the
                    * combine background fell back to the default scheme.
                    local _effsch `"`scheme'"'
                    local _sch_rest `"`_graphopts0'"'
                    while regexm(`"`_sch_rest'"', "(^|[ ,])sch(e|em|eme)?[(] *([^ )]+) *[)]") {
                        local _effsch = regexs(3)
                        local _sch_pos = strpos(`"`_sch_rest'"', regexs(0))
                        local _sch_rest = substr(`"`_sch_rest'"', `_sch_pos' + strlen(regexs(0)), .)
                    }
                    local _lgsch ""
                    if `"`_effsch'"' != "" local _lgsch "scheme(`_effsch')"
                    if `has_adj' {
                        noisily twoway ///
                            (function y = ., range(0 1) pstyle(p1) lpattern(solid) lwidth(medthick)) ///
                            (function y = ., range(0 1) pstyle(p`_ps2') lpattern(solid) lwidth(medthick)) ///
                            (function y = ., range(0 1) pstyle(p1) lpattern(dash) lwidth(medium) lcolor(%60)) ///
                            (function y = ., range(0 1) pstyle(p`_ps2') lpattern(dash) lwidth(medium) lcolor(%60)), ///
                            legend(order(1 "Treated (weighted)" 2 "Control (weighted)" 3 "Treated (raw)" 4 "Control (raw)") ///
                                cols(1) ring(0) position(0) size(medium) symxsize(*1.6) region(lstyle(none))) ///
                            xscale(off) yscale(off) xlabel(none) ylabel(none) xtitle("") ytitle("") ///
                            plotregion(style(none)) graphregion(style(none)) name(`_lgname', replace) `_lgsch'
                    }
                    else {
                        noisily twoway ///
                            (function y = ., range(0 1) pstyle(p1) lwidth(medthick)) ///
                            (function y = ., range(0 1) pstyle(p`_ps2') lwidth(medthick)), ///
                            legend(order(1 "Treated" 2 "Control") ///
                                cols(1) ring(0) position(0) size(medium) symxsize(*1.6) region(lstyle(none))) ///
                            xscale(off) yscale(off) xlabel(none) ylabel(none) xtitle("") ytitle("") ///
                            plotregion(style(none)) graphregion(style(none)) name(`_lgname', replace) `_lgsch'
                    }
                    local _dcols = cond(`_ndist' + 1 <= 3, `_ndist' + 1, cond(`_ndist' + 1 == 4, 2, 3))
                    if `_title_user' {
                        local _dtitle `"`_graph_title'"'
                    }
                    else if `has_adj' {
                        local _dtitle "Covariate Distributions: Raw vs Weighted"
                    }
                    else {
                        local _dtitle "Covariate Distributions: Treated vs Control"
                    }
                    graph combine `_dist_names' `_lgname', cols(`_dcols') name(`name'_dist, replace) ///
                        title(`"`macval(_dtitle)'"') `_lgsch'
                }
                if "`saving'" != "" & !`_other_graph' {
                    _psdash_graph_export, saving("`saving'")
                }
            }
        }
        local graph_rc = _rc
        if "`_lgname'" != "" {
            capture graph drop `_lgname'
            local _lg_drop_rc = _rc
        }
        if `graph_rc' {
            local _psdash_side_rc = `graph_rc'
        }
    }

    * EXPORT TO EXCEL (binary)
    * v1.9.2: the table export does not depend on the graph: a failed
    * saving() no longer skips xlsx(); the first failing rc is still returned.
    if "`xlsx'" != "" {
        capture noisily {
            local _adjopt ""
            if `has_adj' local _adjopt "hasadj"
            _psdash_export_balance, xlsx("`xlsx'") sheet("`macval(sheet)'") ///
                title(`"`macval(title)'"') matrix(`balance_mat') ///
                labels(`_cov_labels') `_adjopt'
            noisily display as text _n "Balance table exported to: " as result "`xlsx'"
        }
        local xlsx_rc = _rc
        if `xlsx_rc' {
            capture restore
            if `_psdash_side_rc' == 0 local _psdash_side_rc = `xlsx_rc'
        }
    }

    local _psdash_return_mode "binary"

    } // end binary path
    else {
    * MULTI-GROUP PATH (K >= 2 non-binary treatment)

    * Mark out missing treatment and every generalized-PS component before
    * checking whether a generated own-arm weight is undefined.
    markout `touse' `treatment'

    * Covariates are required for balance assessment
    if "`covariates'" == "" {
        display as error "covariates() required for balance assessment"
        display as error "  specify covariates or run after an estimation command"
        exit 198
    }

    local _mg_det_psvars ""
    foreach lev of local levels {
        local _this_ps "`_psd_ps_`lev''"
        if "`_this_ps'" != "" local _mg_det_psvars "`_mg_det_psvars' `_this_ps'"
    }
    local _mg_det_opt ""
    if "`_mg_det_psvars'" != "" local _mg_det_opt "detpsvars(`_mg_det_psvars')"
    local _mg_psvar_opt ""
    if "`psvar'" != "" local _mg_psvar_opt "psvar(`psvar')"
    _psdash_mgps_map, multigroup(`multigroup') k(`K') levels(`levels') ///
        treatment(`treatment') samplevar(`touse') `_mg_psvar_opt' ///
        `_mg_det_opt' fallbackps(`mg_ps_fallback') allowempty
    local _mg_psvars "`r(mg_psvars_all)'"
    if "`_mg_psvars'" != "" {
        if "`wvar'" != "" & "`wvar_auto'" != "1" {
            tempvar _touse_pre_ps
            quietly gen byte `_touse_pre_ps' = `touse'
        }
        markout `touse' `_mg_psvars'
        if "`wvar'" != "" & "`wvar_auto'" != "1" {
            quietly count if `_touse_pre_ps' & !`touse'
            local n_ps_dropped = r(N)
            drop `_touse_pre_ps'
        }
    }

    * A two-level treatment not coded 0/1 is still a binary design: check
    * positivity on its propensity score, P(T = second level), as the binary
    * path does. K > 2 has no single PS to check here.
    local n_ps_boundary = 0
    local n_ps_near = 0
    if `K' == 2 {
        local _k2_ps "`psvar'"
        if "`_k2_ps'" == "" & `: word count `_mg_psvars'' == 2 {
            local _k2_ps : word 2 of `_mg_psvars'
        }
        if "`_k2_ps'" != "" {
            _psdash_pscheck `_k2_ps' if `touse', nowarn
            local n_ps_boundary = r(n_ps_boundary)
            local n_ps_near = r(n_ps_near)
        }
    }

    if "`wvar_auto'" == "1" {
        local _ps_idx = 1
        foreach lev of local levels {
            local _own_ps : word `_ps_idx' of `_mg_psvars'
            if "`_own_ps'" != "" {
                quietly count if `touse' & `treatment' == `lev' & ///
                    missing(`wvar') & `_own_ps' == 0
                local n_wt_undefined = `n_wt_undefined' + r(N)
            }
            local _ps_idx = `_ps_idx' + 1
        }
        if `n_wt_undefined' > 0 {
            display as error "`n_wt_undefined' observation(s) have an undefined propensity-based weight"
            display as error "  an observed treatment arm has an exact-zero own-arm propensity score."
            display as error "  Trim those observations or supply valid weights explicitly;"
            display as error "  balance diagnostics cannot silently change the analysis sample."
            exit 459
        }
        * A positive propensity can overflow when inverted. The score is
        * observed, so excluding the row would silently change the sample.
        quietly count if `touse' & missing(`wvar')
        if r(N) > 0 {
            display as error "`r(N)' automatic weight(s) are missing despite nonmissing propensity scores"
            display as error "  check for very small probabilities or supply valid weights explicitly"
            exit 459
        }
    }
    else if "`wvar'" != "" {
        quietly count if `touse' & missing(`wvar')
        local n_wt_dropped = r(N)
    }
    if "`wvar'" != "" markout `touse' `wvar'
    local n_wt_dropped = `n_wt_dropped' + `n_ps_dropped'

    * RB-03/RB-19: materialize the exact fitted design on the final sample.
    _psdash_expand_fv `covariates_spec', touse(`touse')
    local _cov_labels `"`r(labels)'"'
    local _cov_keepidx "`r(keepidx)'"
    local _cov_nall = r(nall)
    local _cov_basevars "`r(basevars)'"
    fvrevar `covariates_spec' if `touse'
    local _allvars "`r(varlist)'"
    local _nfv : word count `_allvars'
    if `_nfv' != `_cov_nall' {
        display as error ///
            "psdash: factor-variable design for covariates(`covariates_spec') could not be reconstructed exactly"
        exit 459
    }
    local _cov_vars ""
    foreach _p of local _cov_keepidx {
        local _cov_vars "`_cov_vars' `: word `_p' of `_allvars''"
    }
    local covariates = strtrim("`_cov_vars'")

    quietly count if `touse'
    if r(N) == 0 {
        display as error "no observations"
        exit 2000
    }
    local N = r(N)

    local varlist "`covariates'"

    * Validate wvar and matched are mutually exclusive
    if "`wvar'" != "" & "`matched'" != "" {
        display as error "wvar() and matched are mutually exclusive"
        exit 198
    }

    * Validate Excel options
    if "`xlsx'" != "" {
        _psdash_validate_path, path(`"`xlsx'"') option(xlsx) extension(xlsx)
    }

    * Set defaults
    if "`format'" == "" local format "%6.3f"
    capture confirm format `format'
    if _rc {
        display as error "format() must be a valid Stata display format"
        exit 198
    }
    local format_lc = lower("`format'")
    if substr("`format_lc'", 1, 2) == "%t" | regexm("`format_lc'", "s$") {
        display as error "format() must be a numeric display format"
        exit 198
    }
    if `"`macval(sheet)'"' == "" local sheet "Balance"
    if `"`macval(title)'"' == "" local title "Covariate Balance Assessment (Multi-Group)"
    if "`name'" == "" local name "psdash_balance"

    * strategies()/distribution() overlays are defined for 0/1 treatment only
    foreach _ovl in strategies distribution {
        if "``_ovl''" != "" {
            if `K' == 2 {
                display as error "`_ovl'() requires a treatment coded 0/1; `treatment' has levels `levels'"
                display as error "  recode it, e.g. {cmd:generate byte t01 = (`treatment' == `: word 2 of `levels'')}"
            }
            else {
                display as error "`_ovl'() is supported for binary treatment only"
            }
            exit 198
        }
    }

    local nvars : word count `varlist'
    local has_adj = ("`wvar'" != "")

    * Validate weights if specified
    if "`wvar'" != "" {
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
            quietly summarize `wvar' if `touse' & `treatment' == `lev'
            if r(sum) <= 0 {
                display as error "group `lev' must have positive total weight"
                exit 198
            }
        }
    }

    local wvar_opt ""
    if "`wvar'" != "" local wvar_opt "wvar(`wvar')"
    _psdash_balance_multigroup `varlist', treatment(`treatment') samplevar(`touse') ///
        levels(`levels') reference(`mg_reference') threshold(`threshold') `wvar_opt' ///
        vrlo(`vrlo') vrhi(`vrhi') labels(`_cov_labels')
    tempname balance_mat
    matrix `balance_mat' = r(balance)
    local contrasts "`r(contrasts)'"
    local n_contrasts = r(n_contrasts)
    local ncols_raw = r(ncols_raw)
    local ncols = r(ncols)
    foreach lev of local levels {
        local n_group_`lev' = r(n_group_`lev')
    }
    scalar `max_smd_raw' = r(max_smd_raw)
    scalar `max_smd_adj' = r(max_smd_adj)
    local max_ks_raw = r(max_ks_raw)
    local max_ks_adj = r(max_ks_adj)
    local n_binary_vr = r(n_binary_vr)
    local vr_na_vars "`r(vr_na_vars)'"
    * RB-12: per-covariate completeness (see the binary branch)
    local n_cov_incomplete = r(n_cov_incomplete)
    local n_cov_min = r(n_cov_min)
    local cov_miss_vars `"`r(cov_miss_vars)'"'
    local n_imbalanced = r(n_imbalanced)
    local n_vr_imbalanced = r(n_vr_imbalanced)
    * RB-08: the engine now returns the worst VR on each scale and the underlying
    * contrast tally; the verdict/display below read them (the multi-group verdict
    * previously referenced max_vr_adj/max_vr_raw that the engine never returned).
    scalar `max_vr_raw' = r(max_vr_raw)
    scalar `max_vr_adj' = r(max_vr_adj)
    local n_vr_imbalanced_raw = r(n_vr_imbalanced_raw)
    local n_vr_imbalanced_adj = r(n_vr_imbalanced_adj)
    local n_vr_contrasts_imbalanced = r(n_vr_contrasts_imbalanced)
    local show_ks = ("`ks'" != "")

    * DISPLAY (multi-group)
    local vr_fmt "%6.2f"
    local ks_fmt "%6.3f"

    mata: st_local("_graph_title", subinstr(subinstr(subinstr(st_local("title"), ///
        char(96), "{c 96}"), char(36), "{c 36}"), char(34), "{c 34}"))
    display as text _n `"`macval(title)'"'
    display as text "Treatment:     " as result "`treatment'" as text " (`K' groups, ref = `mg_reference')"
    display as text "Estimand:      " as result strupper("`estimand'")
    local _ng_col = 16
    foreach lev of local levels {
        * Value label, verbatim and inert (code when unlabelled)
        _psdash_label_text, variable(`treatment') level(`lev')
        local lbl_`lev' `"`r(text)'"'
        local _ng_len = ustrlen("N (Group `lbl_`lev''):") + 2
        if `_ng_len' > `_ng_col' local _ng_col = `_ng_len'
    }
    foreach lev of local levels {
        display as text "N (Group `lbl_`lev''):" _col(`_ng_col') as result %10.0fc `n_group_`lev''
    }
    if "`wvar'" != "" {
        local wvar_label "`wvar'"
        if "`wvar_auto'" == "1" local wvar_label "auto-generated"
        if `"`: char `wvar'[_psdash_label]'"' != "" local wvar_label "auto-generated"
        display as text "Weights:       " as result "`wvar_label'"
    }
    if "`matched'" != "" {
        display as text "Matched:       " as result "Yes"
    }
    if "`source'" != "manual" {
        display as text "Source:        " as result "`source'"
    }
    display as text "Threshold:     " as result %6.3f `threshold'
    display _newline

    * Build display header dynamically
    * For each contrast: SMD avR, VR avR (and optionally KS)
    * Plus Status column
    local hdr_width = 20 + 2  // covariate + " |" separator
    foreach clev of local contrasts {
        * Leave a separator before the SMD/Adj header even for long arm codes.
        local sw_`clev' = max(9, 1 + strlen("SMD `clev'v`mg_reference'"))
        local hdr_width = `hdr_width' + `sw_`clev'' + 8
        if `show_ks' local hdr_width = `hdr_width' + 8
    }
    if `has_adj' {
        foreach clev of local contrasts {
            local hdr_width = `hdr_width' + `sw_`clev'' + 8
            if `show_ks' local hdr_width = `hdr_width' + 8
        }
    }
    local hdr_width = `hdr_width' + 12  // Status

    display as text "{hline `hdr_width'}"

    * Header line 1
    local hdr_line ""
    local hdr_line `"`hdr_line'%20s "Covariate" " {c |}""'

    foreach clev of local contrasts {
        local hdr_line `"`hdr_line' %`sw_`clev''s "SMD `clev'v`mg_reference'" %8s "VR""'
        if `show_ks' local hdr_line `"`hdr_line' %8s "KS""'
    }
    if `has_adj' {
        foreach clev of local contrasts {
            local hdr_line `"`hdr_line' %`sw_`clev''s "Adj `clev'v`mg_reference'" %8s "VR""'
            if `show_ks' local hdr_line `"`hdr_line' %8s "KS""'
        }
    }
    local hdr_line `"`hdr_line' %12s "SMD status""'
    display as text `hdr_line'
    display as text "{hline `hdr_width'}"

    * Display each covariate
    local i = 1
    foreach var of local varlist {
        local varname = abbrev("`: word `i' of `_cov_labels''", 20)
        local row_line ""
        local row_line `"as text %20s "`varname'" " {c |}""'

        * Determine status: IMBALANCED if any contrast exceeds threshold,
        * otherwise UNDEFINED if any verdict-scale SMD is missing (as binary)
        local cov_imbalanced = 0
        local cov_undefined = 0
        local cnum = 0
        foreach clev of local contrasts {
            local cnum = `cnum' + 1
            local col_smd_raw = (`cnum' - 1) * 5 + 3
            local col_vr_raw = (`cnum' - 1) * 5 + 4
            local col_ks_raw = (`cnum' - 1) * 5 + 5

            scalar `smd_raw_v' = `balance_mat'[`i', `col_smd_raw']
            local vr_raw_v = `balance_mat'[`i', `col_vr_raw']
            local ks_raw_v = `balance_mat'[`i', `col_ks_raw']

            * Right-align each formatted cell in its header's column with a
            * guaranteed leading blank (see the binary table).
            local c_smd = strtrim(string(`smd_raw_v', "`format'"))
            local c_vr = strtrim(string(`vr_raw_v', "`vr_fmt'"))
            local row_line `"`row_line' as result %`sw_`clev''s " `c_smd'" %8s " `c_vr'""'
            if `show_ks' {
                local c_ks = strtrim(string(`ks_raw_v', "`ks_fmt'"))
                local row_line `"`row_line' %8s " `c_ks'""'
            }

            if `has_adj' {
                local col_smd_adj = `ncols_raw' + (`cnum' - 1) * 5 + 3
                if !missing(`balance_mat'[`i', `col_smd_adj']) {
                    if abs(`balance_mat'[`i', `col_smd_adj']) > `threshold' {
                        local cov_imbalanced = 1
                    }
                }
                else {
                    local cov_undefined = 1
                }
            }
            else {
                if !missing(`smd_raw_v') {
                    if abs(`smd_raw_v') > `threshold' local cov_imbalanced = 1
                }
                else {
                    local cov_undefined = 1
                }
            }
        }

        if `has_adj' {
            local cnum = 0
            foreach clev of local contrasts {
                local cnum = `cnum' + 1
                local adj_smd_col = `ncols_raw' + (`cnum' - 1) * 5 + 3
                local adj_vr_col = `ncols_raw' + (`cnum' - 1) * 5 + 4
                scalar `smd_adj_v' = `balance_mat'[`i', `adj_smd_col']
                local vr_adj_v = `balance_mat'[`i', `adj_vr_col']
                local c_smd = strtrim(string(`smd_adj_v', "`format'"))
                local c_vr = strtrim(string(`vr_adj_v', "`vr_fmt'"))
                local row_line `"`row_line' as result %`sw_`clev''s " `c_smd'" %8s " `c_vr'""'
                if `show_ks' {
                    local c_ks = strtrim(string(`balance_mat'[`i', `ncols_raw' + (`cnum' - 1) * 5 + 5], "`ks_fmt'"))
                    local row_line `"`row_line' %8s " `c_ks'""'
                }
            }
        }

        if `cov_imbalanced' {
            local row_line `"`row_line' as text _skip(2) "{err}IMBALANCED{txt}""'
        }
        else if `cov_undefined' {
            local row_line `"`row_line' as text _skip(3) "{err}UNDEFINED{txt}""'
        }
        else {
            local row_line `"`row_line' as result %12s "Balanced""'
        }

        display `row_line'
        local i = `i' + 1
    }

    display as text "{hline `hdr_width'}"

    * Summary
    display _newline
    if `has_adj' {
        display as text "Maximum |SMD| (raw):      " as result `format' `max_smd_raw'
        display as text "Maximum |SMD| (adjusted): " as result `format' `max_smd_adj'
    }
    else if "`matched'" != "" {
        display as text "Maximum |SMD| (matched):  " as result `format' `max_smd_raw'
    }
    else {
        display as text "Maximum |SMD| (raw):      " as result `format' `max_smd_raw'
    }
    display as text "Covariates > SMD threshold or undefined:  " as result %3.0f `n_imbalanced' " of " %3.0f `nvars'
    if `n_vr_imbalanced' > 0 {
        * RB-08: report the covariate count (the documented unit) and, when a
        * covariate is imbalanced in more than one contrast, the contrast tally.
        local _vr_contr_note ""
        if `n_vr_contrasts_imbalanced' > `n_vr_imbalanced' {
            local _vr_contr_note "  (`n_vr_contrasts_imbalanced' contrast(s))"
        }
        display as text "VR outside `_vrb':       " as result %3.0f `n_vr_imbalanced' ///
            as text " covariate(s)`_vr_contr_note'"
    }
    if `show_ks' {
        display as text "Maximum KS (raw):            " as result `ks_fmt' `max_ks_raw'
        if `has_adj' {
            display as text "Maximum KS (adjusted):       " as result `ks_fmt' `max_ks_adj'
        }
    }
    display as text "{hline `hdr_width'}"
    if "`vr_na_vars'" != "" {
        display as text "Note: Two-level covariates excluded from the VR count: `vr_na_vars'"
    }
    * RB-12: see the binary branch.
    if `n_cov_incomplete' > 0 {
        display as text "Note: `n_cov_incomplete' covariate(s) have missing values in this sample:" ///
            `" `cov_miss_vars'"'
        display as text "      Their rows use available cases (as few as `n_cov_min' of `N' obs), so row Ns differ."
        display as text "      Use {cmd:psdash combined} or an {cmd:if} clause for one complete-case sample."
    }

    * Verdict (RB-01: SMD *and* VR imbalance are findings; ANY finding forces an
    * IMBALANCED verdict and enters r(warnings). KS remains informational -- it
    * has no accepted universal threshold -- pending the RB-08 status rule.)
    if `has_adj' {
        scalar `_verdict_smd' = `max_smd_adj'
    }
    else {
        scalar `_verdict_smd' = `max_smd_raw'
    }
    local _pf ""
    local _pfn = 0
    if `n_ps_boundary' > 0 {
        display as text "{err}Warning: `n_ps_boundary' observation(s) have PS exactly 0 or 1.{txt}"
        local _pf `"`_pf' | `n_ps_boundary' exact-PS-boundary observation(s)"'
        local ++_pfn
    }
    if `n_ps_near' > 0 {
        display as text "Note: `n_ps_near' additional observation(s) have PS < 0.01 or > 0.99."
    }
    if `n_imbalanced' > 0 {
        local _pf `"`_pf' | `n_imbalanced' of `nvars' covariate(s) exceed the SMD threshold or have undefined SMD"'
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
    if `n_vr_imbalanced' > 0 {
        local _pf `"`_pf' | `n_vr_imbalanced' variance-ratio imbalance(s) (max VR = `=string(cond(`has_adj',`max_vr_adj',`max_vr_raw'),"%5.2f")')"'
        local ++_pfn
    }
    local _pf = strtrim("`_pf'")
    if substr("`_pf'", 1, 1) == "|" local _pf = strtrim(substr("`_pf'", 2, .))
    local _balance_findings `"`_pf'"'
    local _balance_nfind = `_pfn'
    if `_pfn' > 0 {
        display as text _n "Balance: " as text "{err}IMBALANCED{txt}" ///
            as text " (" as result %3.0f `_pfn' as text " finding(s); " ///
            as result %3.0f `n_imbalanced' as text " SMD, " ///
            as result %3.0f `n_vr_imbalanced' as text " VR)"
        display as text "  Consider: {cmd:psdash weights, trim(99) generate(w_trim)} or {cmd:psdash support, crump}"
    }
    else {
        if missing(`_verdict_smd') {
            display as text _n "Balance: " as result "Adequate" ///
                as text " (no covariate has a defined SMD)"
        }
        else {
            display as text _n "Balance: " as result "Adequate" ///
                as text " (max |SMD| = " as result `format' `_verdict_smd' as text ")"
        }
    }

    * LOVE PLOT (multi-group)
    if "`loveplot'" != "" {
        capture noisily {
            quietly {
                * Contrast names use the treatment's value labels when present
                * (codes otherwise), read before preserve/clear removes the
                * variable. _psdash_label_text returns inert, verbatim text.
                foreach lev in `contrasts' `mg_reference' {
                    _psdash_label_text, variable(`treatment') level(`lev')
                    local _gl_`lev' `"`r(text)'"'
                }

                * Row labels: variable (and value) labels unless varnames.
                _psdash_term_label `_cov_labels', `varnames'
                forvalues i = 1/`nvars' {
                    local _plab_`i' `"`r(label_`i')'"'
                }
                preserve

                clear
                set obs `nvars'
                gen str244 covariate = ""
                gen order = _n

                * One raw SMD variable per contrast, plus an adjusted one when
                * weights are applied: the Love plot shows raw and adjusted
                * balance, as the binary plot does.
                local cnum = 0
                foreach clev of local contrasts {
                    local cnum = `cnum' + 1
                    gen double smd_`cnum' = .
                    if `has_adj' gen double smda_`cnum' = .
                }

                local i = 1
                foreach var of local varlist {
                    replace covariate = "`_plab_`i''" in `i'
                    local cnum = 0
                    foreach clev of local contrasts {
                        local cnum = `cnum' + 1
                        local col_smd = (`cnum' - 1) * 5 + 3
                        replace smd_`cnum' = `balance_mat'[`i', `col_smd'] in `i'
                        if `has_adj' {
                            local col_smd = `ncols_raw' + (`cnum' - 1) * 5 + 3
                            replace smda_`cnum' = `balance_mat'[`i', `col_smd'] in `i'
                        }
                    }
                    local i = `i' + 1
                }

                * Sort by max absolute SMD across contrasts (raw and adjusted)
                gen double abs_smd_max = 0
                local cnum = 0
                foreach clev of local contrasts {
                    local cnum = `cnum' + 1
                    replace abs_smd_max = max(abs_smd_max, abs(smd_`cnum'))
                    if `has_adj' replace abs_smd_max = max(abs_smd_max, abs(smda_`cnum'))
                }
                gsort +abs_smd_max
                replace order = _n

                capture label list orderlab
                if !_rc label drop orderlab
                forvalues j = 1/`nvars' {
                    local covname = covariate[`j']
                    label define orderlab `j' "`covname'", add
                }
                label values order orderlab

                if "`scheme'" != "" {
                    local graphoptions `"scheme(`scheme') `graphoptions'"'
                }

                * Dodge the comparisons vertically inside each covariate row
                * (first comparison on top) so their markers do not overlap.
                local ncon : word count `contrasts'
                local dstep = min(0.25, 0.6 / max(`ncon' - 1, 1))
                local cnum = 0
                foreach clev of local contrasts {
                    local ++cnum
                    quietly generate double ypos_`cnum' = order + ((`ncon' + 1) / 2 - `cnum') * `dstep'
                }

                * x range fitted to the data (0, +/-threshold and every SMD)
                local _axvars ""
                forvalues c = 1/`ncon' {
                    local _axvars "`_axvars' smd_`c'"
                    if `has_adj' local _axvars "`_axvars' smda_`c'"
                }
                * psdash combined draws this graph as a dashboard panel (graph combine
                * ignores a sub-graph's size but honours scale()), so it keeps scale 1
                local _ax_sch `"`scheme'"'
                local _ax_rest `"`graphoptions'"'
                while regexm(`"`_ax_rest'"', "(^|[ ,])sch(e|em|eme)?[(] *([^ )]+) *[)]") {
                    local _ax_sch = regexs(3)
                    local _ax_pos = strpos(`"`_ax_rest'"', regexs(0))
                    local _ax_rest = substr(`"`_ax_rest'"', `_ax_pos' + strlen(regexs(0)), .)
                }
                _psdash_balance_axis `_axvars', threshold(`threshold') nvars(`nvars') scheme(`_ax_sch') `_axpanel'
                local _xlab `"`r(xlabel)'"'
                local _xscl `"`r(xscale)'"'
                local _ysz `"`r(ysize)'"'
                local _gscl `"`r(scale)'"'
                _psdash_balance_band, threshold(`threshold') nvars(`nvars')
                local _band_key `"`r(key)'"'
                label values band_y orderlab

                * Build plot command: per contrast, a hollow raw series and,
                * when weighted, a solid adjusted series in the same colour.
                * Series colours follow the active scheme in the order _psdash_pstyles
                * returns: p1, p2, p3, ...; in sequential schemes, where p2 sits next to
                * p1, the order is p1, p6, p2, p3, ... See psdash.sthlp.
                _psdash_pstyles, scheme(`scheme') graphopts(`graphoptions')
                local _pso "`s(order)'"
                local symbol_list "circle diamond triangle square plus X smcircle smsquare"
                local hollow_list "Oh Dh Th Sh plus X smcircle_hollow smsquare_hollow"
                local hsize_list "medlarge medium medlarge medlarge medium medium medlarge medlarge"
                local plot_cmd ""
                local legend_order ""
                local cnum = 0
                local snum = 1
                foreach clev of local contrasts {
                    local cnum = `cnum' + 1
                    local col : word `=mod(`cnum' - 1, 15) + 1' of `_pso'
                    * v1.9.2: the 8 marker shapes cycle (colours cycle over 15);
                    * a 9th contrast (K >= 10) used to get an empty msymbol().
                    local _si = mod(`cnum' - 1, 8) + 1
                    local sym : word `_si' of `symbol_list'
                    local hsym : word `_si' of `hollow_list'
                    local hsz : word `_si' of `hsize_list'
                    local lbl `"`macval(_gl_`clev')' vs `macval(_gl_`mg_reference')'"'
                    * A dashboard cell keys each comparison by its arm alone;
                    * the note names the reference arm.
                    if "`_panel'" != "" local lbl `"`macval(_gl_`clev')'"'
                    if `has_adj' {
                        * One legend key per contrast (its adjusted series);
                        * the note explains hollow = raw, which keeps the
                        * legend narrow enough for a dashboard panel. A thin
                        * connector in the contrast's colour joins raw to adjusted.
                        local ++snum
                        local plot_cmd `"`plot_cmd' (pcspike ypos_`cnum' smd_`cnum' ypos_`cnum' smda_`cnum', pstyle(p`col') lwidth(thin))"'
                        local ++snum
                        local plot_cmd `"`plot_cmd' (scatter ypos_`cnum' smd_`cnum', msymbol(`hsym') msize(`hsz') pstyle(p`col'))"'
                        local ++snum
                        local plot_cmd `"`plot_cmd' (scatter ypos_`cnum' smda_`cnum', msymbol(`sym') pstyle(p`col'))"'
                        local legend_order `"`macval(legend_order)' `snum' `"`macval(lbl)'"'"'
                    }
                    else {
                        local ++snum
                        local plot_cmd `"`plot_cmd' (scatter ypos_`cnum' smd_`cnum', msymbol(`sym') pstyle(p`col'))"'
                        local legend_order `"`macval(legend_order)' `snum' `"`macval(lbl)'"'"'
                    }
                }
                * Legend: one key per comparison plus the band; two rows when crowded
                local legend_layout "rows(1)"
                if `ncon' > 3 local legend_layout "rows(2)"
                if "`_panel'" != "" {
                    * In a dashboard cell the keys wrap onto two rows once their
                    * text would not fit on one.
                    local _lgchars = ustrlen(`"`_band_key'"') + 4
                    foreach clev of local contrasts {
                        local _lgchars = `_lgchars' + ustrlen(`"`macval(_gl_`clev')'"') + 4
                    }
                    local legend_layout = cond(`_lgchars' > 40 | `ncon' > 3, "rows(2)", "rows(1)")
                    local legend_layout "`legend_layout' `_plgsz' region(margin(zero))"
                }
                local legend_order `"`macval(legend_order)' 1 `"`_band_key'"'"'
                local raw_adj_note ""
                if `has_adj' local raw_adj_note `"note("Hollow markers: unadjusted; solid markers: adjusted", size(small))"'
                if "`_panel'" != "" {
                    local _ref_note `"Each key: arm vs `macval(_gl_`mg_reference')' (reference)"'
                    if `has_adj' local raw_adj_note `"note(`"`macval(_ref_note)'"' "Hollow markers: unadjusted; solid markers: adjusted", size(vsmall) margin(zero))"'
                    else local raw_adj_note `"note(`"`macval(_ref_note)'"', size(vsmall) margin(zero))"'
                }

                local plotopts "xline(0, lcolor(gs8) lpattern(solid))"
                * A dashboard cell loses height to the two-line note, so more
                * than four rows need smaller labels to stay apart.
                local _ylsz "small"
                if "`_panel'" != "" & `nvars' > 4 local _ylsz "vsmall"
                local plotopts "`macval(plotopts)' ylabel(1(1)`nvars', valuelabel angle(0) labsize(`_ylsz')) yscale(range(0.5 `=`nvars'+0.5'))"
                local plotopts `"`macval(plotopts)' xlabel(`_xlab'`_pxlsz') xscale(`_xscl')"'
                local plotopts `"`macval(plotopts)' ytitle("") xtitle("Standardized Mean Difference"`_ptsz')"'
                local plotopts `"`macval(plotopts)' title(`"`_graph_title'"')"'
                if "`_panel'" != "" & !regexm(lower(`"`graphoptions'"'), "(^|[^a-z0-9_])graphr(e|eg|egi|egio|egion)?[ ]*[(]") {
                    local plotopts `"`macval(plotopts)' graphregion(margin(t=1 b=1 l=2 r=2))"'
                }
                if !regexm(lower(`"`graphoptions'"'), "`_usershape_re'") local plotopts "`macval(plotopts)' ysize(`_ysz') scale(`_gscl')"

                noisily twoway (rarea band_lo band_hi band_y, horizontal fcolor(gs12%45) lwidth(none)) ///
                    `plot_cmd', ///
                    `macval(plotopts)' ///
                    legend(order(`macval(legend_order)') `legend_layout' position(6)) ///
                    `raw_adj_note' ///
                    `graphoptions' name(`name', replace)

                if "`saving'" != "" {
                    _psdash_graph_export, saving("`saving'")
                }

                restore
            }
        }
        local graph_rc = _rc
        if `graph_rc' {
            capture restore
            local _psdash_side_rc = `graph_rc'
        }
    }

    * EXPORT TO EXCEL (multi-group)
    * v1.9.2: the table export does not depend on the graph: a failed
    * saving() no longer skips xlsx(); the first failing rc is still returned.
    if "`xlsx'" != "" {
        capture noisily {
            local _adjopt ""
            if `has_adj' local _adjopt "hasadj"
            _psdash_export_balance, xlsx("`xlsx'") sheet("`macval(sheet)'") ///
                title(`"`macval(title)'"') matrix(`balance_mat') ///
                labels(`_cov_labels') contrasts(`contrasts') ///
                reference(`mg_reference') `_adjopt'
            noisily display as text _n "Balance table exported to: " as result "`xlsx'"
        }
        local xlsx_rc = _rc
        if `xlsx_rc' {
            capture restore
            if `_psdash_side_rc' == 0 local _psdash_side_rc = `xlsx_rc'
        }
    }

    local _psdash_return_mode "multigroup"

    } // end multi-group path

    } // end capture noisily

    local rc = _rc
    foreach _g in S_1 S_2 S_3 S_4 T_gm_fix_span {
        global `_g' : copy local _saved_`_g'
    }
    * Detection records each GPS column it created, including partial fits.
    foreach _owned_ps of local _psd_owned_ps {
        capture drop `_owned_ps'
    }
    set varabbrev `_vao'
    if `rc' == 0 & "`_psdash_return_mode'" != "" {
        if `_psdash_side_rc' {
            local rc = `_psdash_side_rc'
        }
        return clear
        if "`_psdash_return_mode'" == "binary" {
            return scalar N = `N'
            return scalar N_treated = `n_treated'
            return scalar N_control = `n_control'
            return scalar max_smd_raw = `max_smd_raw'
            return scalar max_vr_raw = `max_vr_raw'
            if `has_adj' {
                return scalar max_smd_adj = `max_smd_adj'
                return scalar max_vr_adj = `max_vr_adj'
            }
            return scalar n_imbalanced = `n_imbalanced'
            return scalar n_vr_imbalanced = `n_vr_imbalanced'
            return scalar n_vr_imbalanced_raw = `n_vr_imbalanced_raw'
            if `has_adj' return scalar n_vr_imbalanced_adj = `n_vr_imbalanced_adj'
            return scalar n_binary_vr = `n_binary_vr'
            return scalar max_ks_raw = `max_ks_raw'
            if `has_adj' return scalar max_ks_adj = `max_ks_adj'
            return scalar threshold = `threshold'
            return scalar n_ps_boundary = `n_ps_boundary'
            return scalar n_ps_near_boundary = `n_ps_near'
            return scalar n_wt_undefined = `n_wt_undefined'
            return scalar n_wt_dropped = `n_wt_dropped'
            if "`vr_na_vars'" != "" return local vr_na_vars "`vr_na_vars'"
            * RB-12: per-covariate completeness of the balance table
            return scalar n_cov_incomplete = `n_cov_incomplete'
            return scalar n_cov_min = `n_cov_min'
            if `n_cov_incomplete' > 0 return local cov_miss_vars `"`cov_miss_vars'"'
            return local treatment "`treatment'"
            return local estimand "`estimand'"
            return local source "`source'"
            return local varlist "`_cov_labels'"
            if "`wvar'" != "" {
                if "`wvar_auto'" == "1" {
                    return local wvar "auto-generated"
                }
                else {
                    return local wvar "`wvar'"
                }
            }
            * SMD matrix keyed by covariate, consumable by puttab/table1_tc (I1)
            tempname _smd_out
            if `has_adj' {
                matrix `_smd_out' = `balance_mat'[1..., 3], `balance_mat'[1..., 8]
                matrix colnames `_smd_out' = SMD_unadj SMD_adj
            }
            else {
                matrix `_smd_out' = `balance_mat'[1..., 3]
                matrix colnames `_smd_out' = SMD_unadj
            }
            if "`smdmatrix'" != "" matrix `smdmatrix' = `_smd_out'
            return matrix smd = `_smd_out'
            return matrix balance = `balance_mat'
        }
        else if "`_psdash_return_mode'" == "multigroup" {
            return scalar N = `N'
            return scalar K = `K'
            foreach lev of local levels {
                return scalar N_group_`lev' = `n_group_`lev''
            }
            return scalar max_smd_raw = `max_smd_raw'
            if `has_adj' {
                return scalar max_smd_adj = `max_smd_adj'
            }
            return scalar n_imbalanced = `n_imbalanced'
            return scalar n_vr_imbalanced = `n_vr_imbalanced'
            return scalar n_vr_imbalanced_raw = `n_vr_imbalanced_raw'
            if `has_adj' return scalar n_vr_imbalanced_adj = `n_vr_imbalanced_adj'
            return scalar n_vr_contrasts_imbalanced = `n_vr_contrasts_imbalanced'
            return scalar max_vr_raw = `max_vr_raw'
            if `has_adj' return scalar max_vr_adj = `max_vr_adj'
            return scalar n_binary_vr = `n_binary_vr'
            return scalar max_ks_raw = `max_ks_raw'
            if `has_adj' return scalar max_ks_adj = `max_ks_adj'
            return scalar threshold = `threshold'
            if `K' == 2 {
                return scalar n_ps_boundary = `n_ps_boundary'
                return scalar n_ps_near_boundary = `n_ps_near'
            }
            return scalar n_wt_undefined = `n_wt_undefined'
            return scalar n_wt_dropped = `n_wt_dropped'
            if "`vr_na_vars'" != "" return local vr_na_vars "`vr_na_vars'"
            * RB-12: per-covariate completeness of the balance table
            return scalar n_cov_incomplete = `n_cov_incomplete'
            return scalar n_cov_min = `n_cov_min'
            if `n_cov_incomplete' > 0 return local cov_miss_vars `"`cov_miss_vars'"'
            return local treatment "`treatment'"
            return local estimand "`estimand'"
            return local source "`source'"
            return local varlist "`_cov_labels'"
            return local levels "`levels'"
            return local reference "`mg_reference'"
            if "`wvar'" != "" {
                if "`wvar_auto'" == "1" {
                    return local wvar "auto-generated"
                }
                else {
                    return local wvar "`wvar'"
                }
            }
            * Per-contrast SMD matrix consumable by puttab/table1_tc (I1)
            tempname _smd_out
            local _smd_ncols = `n_contrasts'
            if `has_adj' local _smd_ncols = `_smd_ncols' * 2
            matrix `_smd_out' = J(`nvars', `_smd_ncols', .)
            forvalues i = 1/`nvars' {
                local cnum = 0
                local outc = 0
                foreach clev of local contrasts {
                    local cnum = `cnum' + 1
                    local outc = `outc' + 1
                    matrix `_smd_out'[`i', `outc'] = `balance_mat'[`i', `=(`cnum'-1)*5+3']
                }
                if `has_adj' {
                    local cnum = 0
                    foreach clev of local contrasts {
                        local cnum = `cnum' + 1
                        local outc = `outc' + 1
                        matrix `_smd_out'[`i', `outc'] = `balance_mat'[`i', `=`ncols_raw'+(`cnum'-1)*5+3']
                    }
                }
            }
            local _smd_cnames ""
            foreach clev of local contrasts {
                local _smd_cnames "`_smd_cnames' SMD_`clev'v`mg_reference'"
            }
            if `has_adj' {
                foreach clev of local contrasts {
                    local _smd_cnames "`_smd_cnames' SMDadj_`clev'v`mg_reference'"
                }
            }
            matrix colnames `_smd_out' = `_smd_cnames'
            local _balrn : rownames `balance_mat'
            matrix rownames `_smd_out' = `_balrn'
            if "`smdmatrix'" != "" matrix `smdmatrix' = `_smd_out'
            return matrix smd = `_smd_out'
            return matrix balance = `balance_mat'
        }
        * RB-01 unified findings surface (both modes)
        if "`_balance_nfind'" == "" local _balance_nfind = 0
        return scalar n_warnings = `_balance_nfind'
        return local warnings `"`_balance_findings'"'

        * RB-05 estimation-sample exclusion ledger (teffects only)
        if "`n_excluded'" != "" {
            return scalar n_excluded = `n_excluded'
            return scalar n_estimation = `n_estimation'
        }
    }
    if `rc' exit `rc'
end

* Love-plot axis helpers (called only from psdash_balance, same file)
capture program drop _psdash_balance_axis
program define _psdash_balance_axis, rclass
    version 16.0
    syntax varlist(numeric), THReshold(string) NVars(integer) [PANEL SCHeme(string)]
    * Range = 0, +/-threshold and every plotted SMD (all series), no fixed floor
    tempname lo hi
    scalar `lo' = -abs(`threshold')
    scalar `hi' = abs(`threshold')
    foreach v of local varlist {
        quietly summarize `v'
        if r(N) > 0 {
            scalar `lo' = min(`lo', r(min))
            scalar `hi' = max(`hi', r(max))
        }
    }
    * Round tick step: the first of a 1-2-2.5-5 ladder giving <= 9 intervals
    local step = .
    foreach cand in .01 .02 .05 .1 .2 .25 .5 1 2 2.5 5 10 20 25 50 100 200 500 1000 {
        if `step' == . & (`hi' - `lo') / `cand' <= 9.0001 local step = `cand'
    }
    * Beyond the ladder (|SMD| in the thousands, e.g. a near-constant
    * covariate): the same 1-2-2.5-5 rule on the range's power of ten, so the
    * axis never carries more than 9 intervals.
    if `step' == . {
        local magnitude = 10^floor(log10((`hi' - `lo') / 9))
        foreach m in 1 2 2.5 5 10 {
            if `step' == . & (`hi' - `lo') / (`m' * `magnitude') <= 9.0001 local step = `m' * `magnitude'
        }
    }
    local kmin = floor(`lo' / `step' + 1e-9)
    local kmax = ceil(`hi' / `step' - 1e-9)
    local xlab ""
    forvalues k = 0/`=`kmax' - `kmin'' {
        local xlab "`xlab' `=strtrim(string((`kmin' + `k') * `step', "%12.8g"))'"
    }
    local pad = 0.04 * (`kmax' - `kmin') * `step'
    return local xlabel "`xlab'"
    return local xscale "range(`=string(`kmin' * `step' - `pad', "%12.8g")' `=string(`kmax' * `step' + `pad', "%12.8g")')"
    * Height proportional to the number of covariate rows
    local ysz = max(3.25, min(12, 1.9 + 0.3 * `nvars'))
    return local ysize = string(`ysz', "%6.2f")
    * Stata sizes text and markers relative to the shorter graph side, so a
    * resized graph rescales its type. Read the scheme's default size from a
    * throwaway graph and rescale so type keeps the scheme's default size.
    local dx = 5.5
    local dy = 4
    tempname probe
    local sch ""
    if "`scheme'" != "" local sch "scheme(`scheme')"
    capture quietly twoway scatteri 0 0, nodraw name(`probe', replace) `sch'
    if !_rc {
        capture quietly graph describe `probe'
        if !_rc {
            local px `"`r(xsize)'"'
            local py `"`r(ysize)'"'
            capture confirm number `px'
            local rcx = _rc
            capture confirm number `py'
            if !`rcx' & !_rc {
                local dx = `px'
                local dy = `py'
            }
        }
        capture graph drop `probe'
        local _probe_drop_rc = _rc
    }
    return local scale = cond("`panel'" != "", "1", string(min(`dx', `dy') / min(`dx', `ysz'), "%6.3f"))
end

capture program drop _psdash_balance_band
program define _psdash_balance_band, rclass
    version 16.0
    syntax , THReshold(string) NVars(integer)
    * Appends two rows holding the |SMD| < threshold band (x from -t to t, y from
    * 0.5 to nvars + 0.5) to the plot dataset; they carry no SMD, so no marker
    * is drawn for them.
    local n0 = _N
    quietly set obs `=`n0' + 2'
    quietly generate double band_lo = .
    quietly generate double band_hi = .
    quietly generate double band_y = .
    quietly replace band_lo = -abs(`threshold') in `=`n0' + 1'/`=`n0' + 2'
    quietly replace band_hi = abs(`threshold') in `=`n0' + 1'/`=`n0' + 2'
    quietly replace band_y = 0.5 in `=`n0' + 1'
    quietly replace band_y = `nvars' + 0.5 in `=`n0' + 2'
    * Leading zero, no rounding of the decimals the user set (0.1, 0.125);
    * psdash combined prints the threshold on its scorecard the same way.
    local tk = strtrim(string(abs(`threshold'), "%10.0g"))
    if substr("`tk'", 1, 1) == "." local tk "0`tk'"
    return local key `"|SMD| < `tk'"'
end
