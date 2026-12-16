*! psdash_detect Version 1.9.6  2026/12/16
*! Report propensity-score auto-detection without running diagnostics
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass

/*
DESCRIPTION:
    Runs the psdash auto-detection layer and reports what it found —
    treatment, PS variable(s), covariates, weights, estimand, source,
    and longitudinal contract state — without running any diagnostic
    panel. This is the transparent dry-run for the 9-mode detector
    (manual, teffects, tmle, ltmle, iivw, msm, tte, logit/probit, mlogit).

    Reachable as "psdash detect ..." or "psdash combined, dryrun".

SYNTAX:
    psdash detect [treatment] [psvar] [if] [in] [, options]

STORED RESULTS:
    r(source)        - detection source
    r(treatment)     - treatment variable
    r(psvar)         - PS variable (or "auto-generated")
    r(covariates)    - detected/supplied covariate list
    r(wvar)          - weight variable (may be empty)
    r(estimand)      - estimand (ate/att/atc)
    r(levels)        - treatment levels (multi-group)
    r(reference)     - reference group (multi-group)
    r(n_covariates)  - covariate count
    r(K)             - number of treatment groups
    r(multigroup)    - 1 if multi-group, 0 if binary
    r(longitudinal)  - 1 if longitudinal LTMLE contract, else 0
    r(n_estimation), r(n_excluded) - estimation-sample ledger (teffects,
                       logit/probit, mlogit auto-detection)
    r(id), r(period), r(regime), r(method), r(contract_version) - longitudinal only
*/

program define psdash_detect, rclass
    version 16.0
    local _vao = c(varabbrev)
    set varabbrev off
    local _psd_owned_ps ""

    capture noisily {
    _psdash_check_tempvars

    syntax [anything] [if] [in], ///
        [COVariates(varlist numeric fv) ///
         Wvar(varname numeric) ///
         ESTImand(string) ///
         REFerence(string) ///
         PSVars(varlist numeric)]

    tempvar touse ps_auto wt_auto
    mark `touse' `if' `in'  // validator-note: mark+markout pattern is equivalent to marksample
    quietly count if `touse'
    if r(N) == 0 error 2000

    local ref_opt ""
    if "`reference'" != "" local ref_opt "reference(`reference')"
    local psvars_opt ""
    if "`psvars'" != "" local psvars_opt "psvars(`psvars')"

    _psdash_detect `anything' , covariates(`covariates') wvar(`wvar') ///
        samplevar(`touse') estimand(`estimand') ///
        psout(`ps_auto') wout(`wt_auto') getwvar ///
        allowlongitudinal `ref_opt' `psvars_opt'

    local treatment "`_psd_treatment'"
    local psvar "`_psd_psvar'"
    local psvar_auto "`_psd_psvar_auto'"
    local det_covariates "`_psd_covariates'"
    local det_wvar "`_psd_wvar'"
    local wvar_auto "`_psd_wvar_auto'"
    local source "`_psd_source'"
    local method "`_psd_method'"
    local contract_version "`_psd_contract_version'"
    local iivw_component "`_psd_iivw_component'"
    local longitudinal "`_psd_longitudinal'"
    local idvar "`_psd_id'"
    local period "`_psd_period'"
    local regime "`_psd_regime'"
    local riskvar "`_psd_riskvar'"
    local psexact "`_psd_psexact'"
    local weight_role "`_psd_weight_role'"
    local multigroup "`_psd_multigroup'"
    local K = `_psd_K'
    local levels "`_psd_levels'"
    local reference_grp "`_psd_reference'"
    * The detector validated and lowercased the estimand (and may have
    * resolved it from a producer contract); report its value, not the case
    * the user typed.
    if "`_psd_estimand'" != "" local estimand "`_psd_estimand'"
    else local estimand = strlower("`estimand'")
    local n_estimation "`_psd_n_estimation'"
    local n_excluded "`_psd_n_excluded'"

    * A successful detection report must identify at least one observation on
    * which the resolved treatment, propensity score(s), and weight (when one
    * was resolved) are jointly usable. Keep the requested sample unchanged;
    * this is a cardinality gate for the report, not an analytical restriction.
    tempvar detect_usable
    quietly gen byte `detect_usable' = `touse'
    markout `detect_usable' `treatment'
    local detect_psvars ""
    if "`multigroup'" != "0" {
        foreach lev of local levels {
            local detect_ps "`_psd_ps_`lev''"
            if "`detect_ps'" != "" {
                local detect_psvars "`detect_psvars' `detect_ps'"
            }
        }
    }
    * A K=2 treatment with non-0/1 levels is "multigroup" but may carry a
    * single positional PS and no per-level columns; gate on it then too.
    if "`detect_psvars'" == "" & "`psvar'" != "" {
        local detect_psvars "`psvar'"
    }
    local detect_psvars : list uniq detect_psvars
    if "`detect_psvars'" != "" markout `detect_usable' `detect_psvars'
    if "`det_wvar'" != "" markout `detect_usable' `det_wvar'
    quietly count if `detect_usable'
    if r(N) == 0 {
        display as error "no observations have usable detected inputs"
        exit 2000
    }
    quietly levelsof `treatment' if `detect_usable', local(detect_levels)
    local detect_K : word count `detect_levels'
    if `detect_K' != `K' {
        display as error "one or more treatment levels have no observations with usable detected inputs"
        display as error "  detected levels: `levels'"
        display as error "  usable levels: `detect_levels'"
        exit 2001
    }
    if "`wvar'" != "" {
        quietly count if `detect_usable' & `wvar' < 0
        if r(N) {
            display as error "weights must be nonnegative"
            exit 198
        }
        foreach lev of local detect_levels {
            quietly count if `detect_usable' & `treatment' == `lev' & `wvar' > 0
            if r(N) == 0 {
                display as error "no positive weights in treatment group `lev'"
                exit 198
            }
        }
    }

    * Use detected covariates/weights if not explicitly provided
    if "`covariates'" == "" & "`det_covariates'" != "" local covariates "`det_covariates'"
    if "`wvar'" == "" & "`det_wvar'" != "" local wvar "`det_wvar'"
    if "`source'" == "iivw" & "`iivw_component'" == "" local iivw_component "treatment"

    local psvar_label "`psvar'"
    if "`psvar_auto'" == "1" local psvar_label "auto-generated"
    local wvar_label "`wvar'"
    if "`wvar_auto'" == "1" local wvar_label "auto-generated"
    * A base level listed with its factor (1b.cat) is not a covariate term.
    local ncovs = 0
    foreach _cov of local covariates {
        if !regexm("`_cov'", "^[0-9]+b[.][^#]+$") local ++ncovs
    }

    * DISPLAY REPORT
    display as text _n as result "psdash detection report" ///
        as text " (dry run — no diagnostics computed)"
    display as text "Source:        " as result "`source'"
    if "`iivw_component'" != "" {
        display as text "Weight component: " as result "treatment IPTW"
    }
    display as text "Treatment:     " as result "`treatment'"
    if "`multigroup'" != "0" {
        display as text "Type:          " as result "multi-group" ///
            as text " (`K' groups; levels: `levels')"
        display as text "Reference:     " as result "`reference_grp'"
    }
    else {
        display as text "Type:          " as result "binary"
    }
    display as text "PS variable:   " as result "`psvar_label'"
    display as text "Covariates:    " as result "`ncovs'" as text " detected/supplied"
    if "`covariates'" != "" {
        display as text "  " as result "`covariates'"
    }
    if "`wvar'" != "" {
        local _wrole_txt ""
        if "`weight_role'" == "analysis" {
            local _wrole_txt " (analysis weight used by `source'_fit)"
        }
        else if "`weight_role'" == "treatment" {
            local _wrole_txt " (treatment weight only, not the analysis weight)"
        }
        else if "`weight_role'" == "user-supplied" {
            local _wrole_txt " (user-supplied)"
        }
        display as text "Weights:       " as result "`wvar_label'" as text "`_wrole_txt'"
    }
    display as text "Estimand:      " as result strupper("`estimand'")
    if "`longitudinal'" == "1" {
        display as text "Longitudinal:  " as result "yes"
        if "`idvar'" != "" display as text "  ID:          " as result "`idvar'"
        if "`period'" != "" display as text "  Period:      " as result "`period'"
        if "`riskvar'" != "" display as text "  Risk set:    " as result "`riskvar'"
        if "`psexact'" != "" display as text "  Score marker: " as result "`psexact'"
        if "`regime'" != "" display as text "  Regime:      " as result "`regime'"
        if "`method'" != "" display as text "  Method:      " as result "`method'"
        if "`contract_version'" != "" {
            display as text "  Contract:    " as result "`contract_version'"
        }
    }
    else {
        display as text "Longitudinal:  " as result "no"
    }
    display as text _n "Run {cmd:psdash combined} (without dryrun) to compute diagnostics."

    * RETURN
    return local source "`source'"
    return local treatment "`treatment'"
    return local psvar "`psvar_label'"
    return local covariates "`covariates'"
    return local wvar "`wvar_label'"
    if "`weight_role'" != "" return local weight_role "`weight_role'"
    return local estimand "`estimand'"
    return scalar n_covariates = `ncovs'
    return scalar psvar_auto = ("`psvar_auto'" == "1")
    return scalar multigroup = ("`multigroup'" != "0")
    return scalar longitudinal = ("`longitudinal'" == "1")
    * Estimation-sample ledger, as every other subcommand posts it
    if "`n_estimation'" != "" {
        return scalar n_estimation = `n_estimation'
        return scalar n_excluded = `n_excluded'
    }
    if "`multigroup'" != "0" {
        return local levels "`levels'"
        return local reference "`reference_grp'"
        return scalar K = `K'
    }
    if "`iivw_component'" != "" {
        return local iivwcomponent "`iivw_component'"
    }
    if "`longitudinal'" == "1" {
        if "`idvar'" != "" return local id "`idvar'"
        if "`period'" != "" return local period "`period'"
        if "`regime'" != "" return local regime "`regime'"
        if "`method'" != "" return local method "`method'"
        if "`contract_version'" != "" return local contract_version "`contract_version'"
        if "`riskvar'" != "" return local riskvar "`riskvar'"
        if "`psexact'" != "" return local psexact "`psexact'"
    }

    }
    local rc = _rc
    foreach _owned_ps of local _psd_owned_ps {
        capture drop `_owned_ps'
    }
    set varabbrev `_vao'
    if `rc' exit `rc'
end
