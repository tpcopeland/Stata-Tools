*! _psdash_detect Version 1.9.7  2026/12/17
*! Auto-detect propensity score components from estimation context
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: nclass
*! Internal helper — not user-facing

/*
DESCRIPTION:
    Resolves treatment variable, PS variable, covariates, and weight variable
    from explicit arguments or the last estimation context (teffects, logit/probit).

    Uses c_local to pass results back to the calling program:
      _psd_treatment   - treatment variable name
      _psd_psvar       - propensity score variable name (first PS col for multi-group)
      _psd_covariates  - covariate list
      _psd_wvar        - weight variable name (may be empty)
      _psd_source      - detection source ("manual", "teffects", "estimation")
      _psd_multigroup  - "1" if K > 2 or K=2 with non-0/1 values, "0" for binary 0/1
      _psd_K           - number of treatment groups
      _psd_levels      - space-separated list of treatment levels
      _psd_reference   - reference group level (smallest by default)
      _psd_longitudinal - "1" for longitudinal LTMLE contract state
      _psd_id          - longitudinal ID variable (LTMLE only)
      _psd_period      - longitudinal period variable (LTMLE only)
      _psd_regime      - longitudinal regime metadata (LTMLE only)
      _psd_contract_version - upstream contract version when available

USAGE:
    _psdash_detect [treatment] [psvar] , [covariates(varlist) wvar(varname) ///
        samplevar(varname) reference(string) psvars(varlist)]
*/

program define _psdash_detect, nclass
    version 16.0
    local _vao = c(varabbrev)
    set varabbrev off
    local _psdash_early_success = 0
    capture noisily {

    * c_local is this helper's entire output contract. Clear every fixed-name
    * field before parsing so a repeated call from the same caller cannot
    * inherit optional metadata from an earlier detection mode.
    foreach _psdash_out in _psd_treatment _psd_psvar _psd_psvar_auto ///
            _psd_covariates _psd_wvar _psd_wvar_auto _psd_source ///
            _psd_estimand _psd_method _psd_contract_version ///
            _psd_iivw_component _psd_iivw_treatment_wvar ///
            _psd_iivw_final_wvar _psd_iivw_visit_wvar ///
            _psd_longitudinal _psd_id _psd_period _psd_regime ///
            _psd_multigroup _psd_K _psd_levels _psd_reference ///
            _psd_n_estimation _psd_n_excluded _psd_ps_0 _psd_ps_1 ///
            _psd_riskvar _psd_psexact _psd_weight_role _psd_owned_ps {
        c_local `_psdash_out' ""
    }

    * Parse using anything to avoid varlist greedy parsing issues
    syntax [anything] , ///
        [COVariates(varlist numeric fv) Wvar(varname) SAMPLEvar(varname) ///
         ESTImand(string) PSOUT(name) WOUT(name) GETWvar CONSUMEWvar ///
         REFerence(string) PSVars(varlist numeric) ALLOWLongitudinal]

    * Named output slots must be fresh. Otherwise preparing one prediction
    * can replace a caller's variable or an earlier prediction in this call.
    if "`psout'" != "" confirm new variable `psout'
    if "`wout'" != "" confirm new variable `wout'
    if "`psout'" != "" & "`psout'" == "`wout'" {
        display as error "psout() and wout() must name different variables"
        exit 110
    }

    * Track whether estimand was explicitly provided; validate if so.
    * We don't default here — teffects auto-detection sets it from e(stat);
    * explicit values are respected regardless of e(stat). Default to ate only
    * after all detection paths have had a chance to set it.
    local _estimand_explicit = ("`estimand'" != "")
    if `_estimand_explicit' {
        local estimand = strlower("`estimand'")
        if !inlist("`estimand'", "ate", "att", "atc") {
            display as error "estimand() must be ate, att, or atc"
            exit 198
        }
    }

    * Validate and extract positional args from anything
    local arg_treatment ""
    local arg_psvar ""
    local nargs = 0

    if "`anything'" != "" {
        tokenize `anything'
        if "`1'" != "" {
            confirm variable `1'
            confirm numeric variable `1'
            local arg_treatment "`1'"
            local nargs = 1
        }
        if "`2'" != "" {
            confirm variable `2'
            confirm numeric variable `2'
            local arg_psvar "`2'"
            local nargs = 2
        }
        if "`3'" != "" {
            display as error "too many variables specified; maximum is 2"
            exit 103
        }
    }

    * A positional PS and psvars() are two answers to one question. The
    * combined dashboard forwards both (its positional PS is one of the
    * psvars() columns); any other pairing would silently discard the
    * positional variable, so refuse it.
    if "`arg_psvar'" != "" & "`psvars'" != "" {
        local _psv_has_arg : list arg_psvar in psvars
        if !`_psv_has_arg' {
            display as error "propensity score `arg_psvar' is not one of psvars(`psvars')"
            display as error "  specify the propensity score either as the second variable or in psvars(), not both"
            exit 198
        }
    }

    * -----------------------------------------------------------------
    * Strategy 1: Explicit arguments provided
    * -----------------------------------------------------------------
    if "`arg_treatment'" != "" & ("`arg_psvar'" != "" | "`psvars'" != "") {
        c_local _psd_treatment "`arg_treatment'"
        c_local _psd_source "manual"

        * Covariates: use explicit or leave empty for caller to handle
        if "`covariates'" != "" {
            c_local _psd_covariates "`covariates'"
        }

        * Weights: use explicit if given
        if "`wvar'" != "" {
            c_local _psd_wvar "`wvar'"
            c_local _psd_wvar_auto "0"
        }
        if "`estimand'" == "" local estimand "ate"
        c_local _psd_estimand "`estimand'"

        * --- Multi-group detection for manual mode ---
        * Discover treatment levels
        local _sv_levelsof ""
        local _sv_opt ""
        if "`samplevar'" != "" {
            local _sv_levelsof "if `samplevar'"
            local _sv_opt "samplevar(`samplevar')"
        }
        _psdash_validate_levels, variable(`arg_treatment') `_sv_opt'
        quietly levelsof `arg_treatment' `_sv_levelsof', local(_trt_levels)
        local _K : word count `_trt_levels'

        if `_K' < 2 {
            if `_K' == 0 {
                c_local _psd_treatment "`arg_treatment'"
                c_local _psd_multigroup "0"
                c_local _psd_K "0"
                c_local _psd_levels ""
                c_local _psd_reference ""
                if "`arg_psvar'" != "" c_local _psd_psvar "`arg_psvar'"
                c_local _psd_psvar_auto "0"
                c_local _psd_source "manual"
                if "`estimand'" == "" local estimand "ate"
                c_local _psd_estimand "`estimand'"
                local _psdash_early_success = 1
                exit 498
            }
            display as error "treatment must have at least 2 levels"
            exit 198
        }

        * Determine if this is a classic binary 0/1 case
        local _is_binary01 = 0
        if `_K' == 2 {
            local _lev1 : word 1 of `_trt_levels'
            local _lev2 : word 2 of `_trt_levels'
            if ("`_lev1'" == "0" & "`_lev2'" == "1") {
                local _is_binary01 = 1
            }
        }

        if !`_is_binary01' {
            _psdash_validate_levels, levels(`_trt_levels')
        }

        * Set multi-group c_locals
        c_local _psd_K "`_K'"
        c_local _psd_levels "`_trt_levels'"

        if `_is_binary01' {
            c_local _psd_multigroup "0"
            c_local _psd_reference "0"
            _psdash_detect_ref01 `reference'
            * Classic binary: use single psvar. A positional PS that sits in
            * psvars() is resolved through the psvars() branch below, so the
            * two-column form is validated and mapped by level; it must then
            * be the level-1 column (D2: a positional P(A=0|X) inverted the
            * weights at rc 0).
            if "`arg_psvar'" != "" & "`psvars'" == "" {
                * D7: the same [0,1] check as every other manual PS route, so
                * detect and a dryrun refuse what the real run refuses.
                local _sv_cond "1"
                if "`samplevar'" != "" local _sv_cond "`samplevar'"
                quietly count if `_sv_cond' & !missing(`arg_psvar') ///
                    & (`arg_psvar' < 0 | `arg_psvar' > 1)
                if r(N) > 0 {
                    display as error "propensity scores must be in [0,1]"
                    display as error "  `arg_psvar' has values outside [0,1]"
                    exit 198
                }
                c_local _psd_psvar "`arg_psvar'"
            }
            else if "`psvars'" != "" {
                * RB-12: psvars() follows the documented multi-group convention --
                * one variable per treatment level, ordered ascending. For a binary
                * 0/1 treatment that makes the FIRST element P(A=0|X) and the SECOND
                * P(A=1|X). Every binary formula in this package treats the PS slot
                * as P(A=1|X), so taking the first element silently inverted the
                * weights and every diagnostic derived from them, at rc=0. Map by
                * level and run the same sum-to-1 / [0,1] validation the multi-group
                * branch gets.
                local _n_psv : word count `psvars'
                local _sv_cond "1"
                if "`samplevar'" != "" local _sv_cond "`samplevar'"
                if `_n_psv' == 1 {
                    * A lone variable is the ordinary binary propensity score
                    * P(A=1|X); there is no level ordering to honour.
                    quietly count if `_sv_cond' & !missing(`psvars') ///
                        & (`psvars' < 0 | `psvars' > 1)
                    if r(N) > 0 {
                        display as error "propensity scores must be in [0,1]"
                        exit 198
                    }
                    c_local _psd_psvar "`psvars'"
                }
                else if `_n_psv' == 2 {
                    local _sample_opt ""
                    if "`samplevar'" != "" local _sample_opt "samplevar(`samplevar')"
                    _psdash_validate_psvars `psvars', levels(`_trt_levels') ///
                        k(2) `_sample_opt'
                    if "`arg_psvar'" != "" & "`arg_psvar'" != "`r(ps_1)'" {
                        display as error "propensity score `arg_psvar' is the P(A=0|X) column of psvars(`psvars')"
                        display as error "  binary diagnostics use P(A=1|X); give `r(ps_1)' as the propensity score,"
                        display as error "  or omit the positional propensity score"
                        exit 198
                    }
                    c_local _psd_ps_0 "`r(ps_0)'"
                    c_local _psd_ps_1 "`r(ps_1)'"
                    c_local _psd_psvar "`r(ps_1)'"
                }
                else {
                    display as error "psvars() takes 1 or 2 variables for a binary 0/1 treatment"
                    display as error "  with 2, order them by treatment level: P(A=0|X) then P(A=1|X)"
                    display as error "  psvars provided: `_n_psv'"
                    exit 198
                }
            }
            c_local _psd_psvar_auto "0"
        }
        else {
            * Multi-group path (K>2, or K=2 with non-0/1 values)
            c_local _psd_multigroup "1"

            * RB-06: atc targets a single control population and is not uniquely
            * defined once there are three or more arms. Reject it here rather than
            * silently substitute generalized ATE weights while returning
            * r(estimand)=atc. (K=2 with arbitrary levels keeps a well-defined atc,
            * handled by the binary weight formulas below.)
            if "`estimand'" == "atc" & `_K' > 2 {
                display as error "estimand(atc) is not uniquely defined for a multi-valued treatment (K=`_K')"
                display as error "  atc targets a single control population; with K>2 arms there is no"
                display as error "  unique control arm. Fit a binary contrast, or use estimand(att)"
                display as error "  with reference() to target a named arm."
                exit 198
            }

            * Reference group: explicit or smallest level
            if "`reference'" != "" {
                * Validate reference exists in levels
                local _ref_found = 0
                foreach _lv of local _trt_levels {
                    if "`reference'" == "`_lv'" local _ref_found = 1
                }
                if !`_ref_found' {
                    display as error "reference(`reference') is not a treatment level"
                    display as error "  treatment levels: `_trt_levels'"
                    exit 198
                }
                c_local _psd_reference "`reference'"
            }
            else {
                * Default: smallest level (first from levelsof, which sorts ascending)
                local _ref_default : word 1 of `_trt_levels'
                c_local _psd_reference "`_ref_default'"
            }

            * For multi-group, require psvars() with K variables
            if "`psvars'" == "" {
                * Allow single psvar with K=2 non-0/1
                if `_K' == 2 & "`arg_psvar'" != "" {
                    * For K=2 non-0/1, single PS is P(treatment=level2|X)
                    local _sv_cond "1"
                    if "`samplevar'" != "" local _sv_cond "`samplevar'"
                    quietly count if `_sv_cond' & !missing(`arg_psvar') ///
                        & (`arg_psvar' < 0 | `arg_psvar' > 1)
                    if r(N) > 0 {
                        display as error "propensity scores must be in [0,1]"
                        exit 198
                    }
                    c_local _psd_psvar "`arg_psvar'"
                    c_local _psd_psvar_auto "0"
                }
                else if `_K' > 2 {
                    display as error "multi-group treatment requires psvars() with `_K' PS variables"
                    display as error "  one per treatment level: `_trt_levels'"
                    exit 198
                }
            }
            else {
                local _sample_opt ""
                if "`samplevar'" != "" local _sample_opt "samplevar(`samplevar')"
                _psdash_validate_psvars `psvars', levels(`_trt_levels') ///
                    k(`_K') `_sample_opt'
                local _mg_pslist ""
                foreach _lv of local _trt_levels {
                    c_local _psd_ps_`_lv' "`r(ps_`_lv')'"
                    local _mg_pslist "`_mg_pslist' `r(ps_`_lv')'"
                }
                c_local _psd_psvar "`r(first_psvar)'"
                c_local _psd_psvar_auto "0"
            }

            * Auto-generate weights for multi-group if getwvar requested
            if "`getwvar'" != "" & "`wvar'" == "" {
                if `_K' == 2 & "`psvars'" == "" & "`arg_psvar'" != "" {
                    local _mgwt_ps "oneps(`arg_psvar')"
                }
                else local _mgwt_ps "pslist(`_mg_pslist')"
                _psdash_detect_mgwt, treatment(`arg_treatment') ///
                    levels(`_trt_levels') estimand(`estimand') ///
                    reference(`reference') `_mgwt_ps' wout(`wout') ///
                    samplevar(`samplevar')
                c_local _psd_wvar "`_mgwt_storage'"
                c_local _psd_wvar_auto "1"
            }
        }
        local _psdash_early_success = 1
        exit 498
    }

    * D6: teffects and the targetlearn producers take their propensity scores
    * from the fit, never from psvars(); without a treatment variable Strategy
    * 1 cannot consume psvars() either, so it would be discarded unseen.
    if `nargs' == 0 & "`psvars'" != "" & ///
            inlist("`e(cmd)'", "teffects", "tmle", "ltmle", "ltmle_surv") {
        display as error "psvars() is not used after `e(cmd)' without a treatment variable"
        display as error "  `e(cmd)' supplies its own propensity scores; omit psvars(), or give the"
        display as error "  treatment first, e.g. {cmd:psdash {it:subcmd} treatment, psvars(...)}"
        exit 198
    }

    * Persisted targetlearn contracts survive save/reload while e() does not.
    * Refuse an ambiguous dataset rather than choosing one contract by order.
    local _tmle_saved : char _dta[_tmle_estimated]
    local _ltmle_saved : char _dta[_ltmle_estimated]
    * D4: a persisted (non-active) targetlearn contract and an active
    * teffects/logit/probit/mlogit fit are two candidate propensity models;
    * which is newer cannot be known once the data were saved and reloaded.
    * Refuse, as for the tmle-vs-ltmle ambiguity below, rather than let the
    * stale contract override the fit the user just ran.
    * iivw/msm/tte contracts are resolved first (their weighting fits leave
    * a stale logit e()), so they keep their precedence here.
    local _wt_contract : char _dta[_iivw_weighted]
    if "`_wt_contract'" != "1" local _wt_contract : char _dta[_msm_weighted]
    if "`_wt_contract'" != "1" local _wt_contract : char _dta[_tte_weighted]
    if `nargs' == 0 & "`psvars'" == "" & "`_wt_contract'" != "1" & ///
            ("`_tmle_saved'" == "1" | "`_ltmle_saved'" == "1") & ///
            inlist("`e(cmd)'", "teffects", "logit", "probit", "logistic", "mlogit") {
        local _tl_saved = cond("`_tmle_saved'" == "1", "tmle", "ltmle")
        display as error "a persisted `_tl_saved' contract and an active `e(cmd)' fit are both present"
        display as error "  psdash cannot tell which propensity model to diagnose; specify the"
        display as error "  treatment and propensity-score variables explicitly"
        exit 198
    }
    if `nargs' == 0 & "`psvars'" == "" & ///
            "`_tmle_saved'" == "1" & "`_ltmle_saved'" == "1" & ///
            !inlist("`e(cmd)'", "tmle", "ltmle", "ltmle_surv") {
        display as error "multiple persisted targetlearn contracts are present"
        display as error "  specify treatment and propensity-score variables explicitly"
        exit 198
    }

    * -----------------------------------------------------------------
    * Strategy 1b: Auto-detect from iivw dataset contract
    * -----------------------------------------------------------------
    if `nargs' == 0 & "`psvars'" == "" {
        local iivw_weighted : char _dta[_iivw_weighted]
        if "`iivw_weighted'" == "1" {
            * RB-07: verify the iivw weighting contract with iivw's own guard
            * before trusting any of its characteristics (fail closed on stale,
            * unsigned, or unverifiable state).
            _psdash_verify_producer iivw : _iivw_check_weighted
            local iivw_wtype : char _dta[_iivw_weighttype]
            local iivw_wtype = strlower("`iivw_wtype'")

            if !inlist("`iivw_wtype'", "iptw", "fiptiw") {
                display as error "last iivw_weight run has no treatment propensity-score component"
                display as error "  use iivw_balance for visit-intensity diagnostics"
                display as error "  or rerun iivw_weight with treat() and treat_cov() for IPTW/FIPTIW diagnostics"
                exit 198
            }

            local iivw_treat : char _dta[_iivw_treat]
            local iivw_psvar : char _dta[_iivw_ps_var]
            local iivw_twvar : char _dta[_iivw_tw_var]
            local iivw_iwvar : char _dta[_iivw_iw_var]
            local iivw_wvar_final : char _dta[_iivw_weight_var]
            local iivw_covars : char _dta[_iivw_treat_covars]
            local iivw_estimand : char _dta[_iivw_ps_estimand]
            local iivw_contract : char _dta[_iivw_contract_version]

            if "`iivw_treat'" == "" {
                display as error "iivw contract does not identify a treatment variable"
                exit 198
            }
            confirm variable `iivw_treat'
            confirm numeric variable `iivw_treat'

            if "`iivw_psvar'" == "" {
                display as error "iivw contract does not identify a treatment propensity score variable"
                exit 198
            }
            confirm variable `iivw_psvar'
            confirm numeric variable `iivw_psvar'

            if "`iivw_covars'" == "" {
                display as error "iivw contract does not identify treatment-model covariates"
                exit 198
            }
            foreach _iivw_cov of local iivw_covars {
                confirm variable `_iivw_cov'
                confirm numeric variable `_iivw_cov'
            }

            if "`iivw_twvar'" == "" {
                display as error "iivw contract does not identify the treatment weight variable"
                exit 198
            }
            confirm variable `iivw_twvar'
            confirm numeric variable `iivw_twvar'

            if "`iivw_wvar_final'" != "" {
                confirm variable `iivw_wvar_final'
                confirm numeric variable `iivw_wvar_final'
            }
            if "`iivw_iwvar'" != "" {
                confirm variable `iivw_iwvar'
                confirm numeric variable `iivw_iwvar'
            }

            local _sv_levelsof ""
            if "`samplevar'" != "" local _sv_levelsof "if `samplevar'"
            * R-PSD-1: cap the group count before listing the levels.
            local _sv_card ""
            if "`samplevar'" != "" local _sv_card "samplevar(`samplevar')"
            _psdash_validate_levels, cardinality(`iivw_treat') `_sv_card'
            quietly levelsof `iivw_treat' `_sv_levelsof', local(_trt_levels)
            local _K : word count `_trt_levels'
            if `_K' < 2 {
                display as error "treatment must have at least 2 levels"
                exit 198
            }
            if `_K' != 2 {
                display as error "iivw propensity diagnostics require binary 0/1 treatment"
                exit 198
            }
            local _lev1 : word 1 of `_trt_levels'
            local _lev2 : word 2 of `_trt_levels'
            if !("`_lev1'" == "0" & "`_lev2'" == "1") {
                display as error "iivw propensity diagnostics require binary 0/1 treatment"
                exit 198
            }

            local iivw_wvar "`wvar'"
            local iivw_wvar_auto "0"
            if "`iivw_wvar'" == "" local iivw_wvar "`iivw_twvar'"

            if "`iivw_estimand'" == "" local iivw_estimand "ate"
            local iivw_estimand = strlower("`iivw_estimand'")
            * The diagnosed weight is iivw's own treatment weight, which targets
            * the stamped estimand. An explicit estimand() that disagrees cannot
            * relabel those weights; it is honoured only where the caller does
            * not consume the producer weight (PS-only panels, or wvar()).
            if `_estimand_explicit' & "`estimand'" != "`iivw_estimand'" {
                * consumewvar: the caller (psdash combined's balance panel) uses
                * the returned producer weight even though it did not ask for
                * one to be generated.
                if ("`getwvar'" != "" | "`consumewvar'" != "") & "`wvar'" == "" {
                    display as error "estimand(`estimand') does not match the iivw contract estimand (`iivw_estimand')"
                    display as error "  the iivw treatment weight targets `iivw_estimand'; omit estimand(),"
                    display as error "  or supply weights for `estimand' with wvar()"
                    exit 198
                }
                local iivw_estimand "`estimand'"
            }

            c_local _psd_treatment "`iivw_treat'"
            c_local _psd_psvar "`iivw_psvar'"
            c_local _psd_psvar_auto "0"
            c_local _psd_covariates "`iivw_covars'"
            c_local _psd_wvar "`iivw_wvar'"
            c_local _psd_wvar_auto "`iivw_wvar_auto'"
            c_local _psd_source "iivw"
            c_local _psd_estimand "`iivw_estimand'"
            c_local _psd_contract_version "`iivw_contract'"
            c_local _psd_multigroup "0"
            c_local _psd_K "2"
            c_local _psd_levels "0 1"
            c_local _psd_reference "0"
            _psdash_detect_ref01 `reference'
            c_local _psd_iivw_component "treatment"
            c_local _psd_iivw_treatment_wvar "`iivw_twvar'"
            c_local _psd_iivw_final_wvar "`iivw_wvar_final'"
            c_local _psd_iivw_visit_wvar "`iivw_iwvar'"
            local _psdash_early_success = 1
            exit 498
        }
    }

    * -----------------------------------------------------------------
    * Strategy 1b-msm: Auto-detect from longitudinal msm contract state
    * -----------------------------------------------------------------
    * Checked before the e(cmd) strategies because msm_weight fits logit
    * internally, leaving a stale e(cmd)=="logit" that would otherwise mis-route.
    if `nargs' == 0 & "`psvars'" == "" {
        local msm_weighted : char _dta[_msm_weighted]
        if "`msm_weighted'" == "1" {
            * RB-07: verify the msm weighting contract with msm's own guard.
            _psdash_verify_producer msm : _msm_check_weighted
            if "`allowlongitudinal'" == "" {
                display as error "last msm_weight run is longitudinal"
                display as error "  pooled psdash subcommands are not run automatically after msm_weight"
                display as error "  use {cmd:psdash combined} for longitudinal diagnostics"
                display as error "  or specify treatment and propensity score variables explicitly"
                exit 198
            }

            local msm_treat   : char _dta[_msm_treatment]
            local msm_psvar   : char _dta[_msm_ps_var]
            local msm_period  : char _dta[_msm_period]
            local msm_id      : char _dta[_msm_id]
            local msm_twvar   : char _dta[_msm_tw_var]
            local msm_wfinal  : char _dta[_msm_weight_var]
            local msm_covars  : char _dta[_msm_ps_covars]
            if "`msm_covars'" == "" local msm_covars : char _dta[_msm_covariates]
            local msm_estimand : char _dta[_msm_estimand]
            local msm_contract : char _dta[_msm_contract_version]

            if "`msm_treat'" == "" {
                display as error "msm contract does not identify a treatment variable"
                exit 198
            }
            confirm variable `msm_treat'
            confirm numeric variable `msm_treat'

            if "`msm_psvar'" == "" {
                display as error "msm contract does not identify a treatment propensity score variable"
                display as error "  rerun {cmd:msm_weight} to generate _msm_ps"
                exit 198
            }
            confirm variable `msm_psvar'
            confirm numeric variable `msm_psvar'

            if "`msm_period'" == "" {
                display as error "msm contract does not identify a period variable"
                exit 198
            }
            confirm variable `msm_period'
            confirm numeric variable `msm_period'
            if "`msm_id'" != "" confirm variable `msm_id'

            * Weight: explicit wvar, else the analysis weight msm_fit uses
            * (_msm_weight_var: treatment x censoring, after truncation), else
            * the treatment-only weight. The role travels with the weight so
            * the output can say which one was diagnosed.
            local msm_wvar "`wvar'"
            local msm_wrole "user-supplied"
            if "`msm_wvar'" == "" {
                local msm_wvar "`msm_wfinal'"
                local msm_wrole "analysis"
            }
            if "`msm_wvar'" == "" {
                local msm_wvar "`msm_twvar'"
                local msm_wrole "treatment"
            }
            else if "`wvar'" != "" {
                if "`wvar'" == "`msm_wfinal'" local msm_wrole "analysis"
                else if "`wvar'" == "`msm_twvar'" local msm_wrole "treatment"
            }
            if "`msm_wvar'" == "" {
                display as error "msm contract does not identify a weight variable"
                exit 198
            }
            confirm variable `msm_wvar'
            confirm numeric variable `msm_wvar'

            * Risk set: msm stamps the treatment-decision risk-set indicator.
            * Contract 1.1 names it in _msm_risk_var; contract 1.0 (msm
            * 1.4.12) creates _msm_decision_risk without naming it. Rows
            * outside the risk set (after the outcome or censoring) are not
            * treatment decisions and are not diagnosed.
            local msm_riskvar : char _dta[_msm_risk_var]
            if "`msm_riskvar'" != "" {
                capture confirm numeric variable `msm_riskvar', exact
                if _rc {
                    display as error "msm contract names risk-set variable `msm_riskvar', which is not a numeric variable in the data"
                    display as error "  rerun {cmd:msm_weight}"
                    exit 459
                }
            }
            else {
                capture confirm numeric variable _msm_decision_risk, exact
                if !_rc local msm_riskvar "_msm_decision_risk"
            }

            if "`msm_estimand'" == "" local msm_estimand "ate"
            local msm_estimand = strlower("`msm_estimand'")
            * As for iivw: the producer weight fixes the estimand.
            if `_estimand_explicit' & "`estimand'" != "`msm_estimand'" {
                if "`wvar'" == "" {
                    display as error "estimand(`estimand') does not match the msm contract estimand (`msm_estimand')"
                    display as error "  longitudinal diagnostics use the producer's weights and cannot change the estimand"
                    exit 198
                }
                local msm_estimand "`estimand'"
            }

            if "`covariates'" != "" {
                c_local _psd_covariates "`covariates'"
            }
            else if "`msm_covars'" != "" {
                _psdash_strip_fv `"`msm_covars'"'
                c_local _psd_covariates "`_psd_stripped_covars'"
            }

            c_local _psd_treatment "`msm_treat'"
            c_local _psd_psvar "`msm_psvar'"
            c_local _psd_psvar_auto "0"
            c_local _psd_wvar "`msm_wvar'"
            c_local _psd_wvar_auto "0"
            c_local _psd_source "msm"
            c_local _psd_riskvar "`msm_riskvar'"
            c_local _psd_weight_role "`msm_wrole'"
            c_local _psd_contract_version "`msm_contract'"
            c_local _psd_longitudinal "1"
            c_local _psd_id "`msm_id'"
            c_local _psd_period "`msm_period'"
            c_local _psd_multigroup "0"
            c_local _psd_K "2"
            c_local _psd_levels "0 1"
            c_local _psd_reference "0"
            _psdash_detect_ref01 `reference'
            c_local _psd_estimand "`msm_estimand'"
            local _psdash_early_success = 1
            exit 498
        }
    }

    * -----------------------------------------------------------------
    * Strategy 1b-tte: Auto-detect from longitudinal tte contract state
    * -----------------------------------------------------------------
    * Checked before the e(cmd) strategies for the same reason as msm:
    * tte_weight fits logit internally and leaves a stale e(cmd).
    if `nargs' == 0 & "`psvars'" == "" {
        local tte_weighted : char _dta[_tte_weighted]
        if "`tte_weighted'" == "1" {
            * RB-07: verify the tte weighting contract with tte's own guard
            * (re-derives the weight data signature; rejects a modified dataset).
            _psdash_verify_producer tte : _tte_get_weight_state, required
            if "`allowlongitudinal'" == "" {
                display as error "last tte_weight run is longitudinal"
                display as error "  pooled psdash subcommands are not run automatically after tte_weight"
                display as error "  use {cmd:psdash combined} for longitudinal diagnostics"
                display as error "  or specify treatment and propensity score variables explicitly"
                exit 198
            }

            local tte_treat    : char _dta[_tte_treatment]
            local tte_psvar    : char _dta[_tte_pscore_var]
            local tte_period   : char _dta[_tte_period]
            local tte_id       : char _dta[_tte_id]
            local tte_wfinal   : char _dta[_tte_weight_var]
            local tte_covars   : char _dta[_tte_covariates]
            local tte_estimand : char _dta[_tte_estimand]
            local tte_contract : char _dta[_tte_contract_version]

            if "`tte_treat'" == "" {
                display as error "tte contract does not identify a treatment variable"
                exit 198
            }
            confirm variable `tte_treat'
            confirm numeric variable `tte_treat'

            if "`tte_psvar'" == "" {
                display as error "tte contract does not identify a treatment propensity score variable"
                display as error "  rerun {cmd:tte_weight} with {cmd:save_ps} to keep the switch/treatment score,"
                display as error "  or specify treatment and propensity score variables explicitly"
                exit 198
            }
            confirm variable `tte_psvar'
            confirm numeric variable `tte_psvar'

            if "`tte_period'" == "" {
                display as error "tte contract does not identify a period variable"
                exit 198
            }
            confirm variable `tte_period'
            confirm numeric variable `tte_period'
            if "`tte_id'" != "" confirm variable `tte_id'

            * tte marks every saved score: 1 = exact 0/1 set without a model
            * (constant-action rule), 0 = model estimate, missing = no score,
            * because the row is not a treatment decision (a PP grace period).
            * Trust only a marker the weight signature covers.
            local tte_psexact : char _dta[_tte_psexact_var]
            if "`tte_psexact'" != "" {
                local tte_sigvars : char _dta[_tte_weight_sigvars]
                capture confirm numeric variable `tte_psexact', exact
                if _rc | !`: list tte_psexact in tte_sigvars' {
                    display as error "tte contract names constant-action marker `tte_psexact', which is not a numeric variable signed by tte_weight"
                    display as error "  rerun {cmd:tte_weight} with {cmd:save_ps}"
                    exit 459
                }
            }

            local tte_wvar "`wvar'"
            if "`tte_wvar'" == "" local tte_wvar "`tte_wfinal'"
            if "`tte_wvar'" == "" {
                display as error "tte contract does not identify a weight variable"
                exit 198
            }
            confirm variable `tte_wvar'
            confirm numeric variable `tte_wvar'

            if "`tte_estimand'" == "" local tte_estimand "ate"
            local tte_estimand = strlower("`tte_estimand'")
            * As for iivw: the producer weight fixes the estimand.
            if `_estimand_explicit' & "`estimand'" != "`tte_estimand'" {
                if "`wvar'" == "" {
                    display as error "estimand(`estimand') does not match the tte contract estimand (`tte_estimand')"
                    display as error "  longitudinal diagnostics use the producer's weights and cannot change the estimand"
                    exit 198
                }
                local tte_estimand "`estimand'"
            }

            if "`covariates'" != "" {
                c_local _psd_covariates "`covariates'"
            }
            else if "`tte_covars'" != "" {
                _psdash_strip_fv `"`tte_covars'"'
                c_local _psd_covariates "`_psd_stripped_covars'"
            }

            c_local _psd_treatment "`tte_treat'"
            c_local _psd_psvar "`tte_psvar'"
            c_local _psd_psvar_auto "0"
            c_local _psd_wvar "`tte_wvar'"
            c_local _psd_wvar_auto "0"
            c_local _psd_source "tte"
            c_local _psd_psexact "`tte_psexact'"
            c_local _psd_contract_version "`tte_contract'"
            c_local _psd_longitudinal "1"
            c_local _psd_id "`tte_id'"
            c_local _psd_period "`tte_period'"
            c_local _psd_multigroup "0"
            c_local _psd_K "2"
            c_local _psd_levels "0 1"
            c_local _psd_reference "0"
            _psdash_detect_ref01 `reference'
            c_local _psd_estimand "`tte_estimand'"
            local _psdash_early_success = 1
            exit 498
        }
    }

    * -----------------------------------------------------------------
    * Strategy 1c: Auto-detect from cross-sectional tmle contract state
    * -----------------------------------------------------------------
    local _tmle_active = ("`e(cmd)'" == "tmle")
    if `_tmle_active' | (`nargs' == 0 & "`psvars'" == "" & ///
            "`_tmle_saved'" == "1" & "`_ltmle_saved'" != "1") {
        * RB-07: verify the tmle estimation contract with tmle's own guard.
        local _tmle_guard "_tmle_get_context, context(psdash)"
        if !`_tmle_active' local _tmle_guard "_tmle_get_context, context(psdash) persisted"
        _psdash_verify_producer tmle : `_tmle_guard'
        * I4: active estimates are read from e() alone and persisted state
        * from _dta[] alone; a stale characteristic never fills an e() gap.
        local tmle_treatment ""
        if `_tmle_active' local tmle_treatment "`e(treatment)'"
        else local tmle_treatment : char _dta[_tmle_treatment]
        if "`tmle_treatment'" == "" {
            display as error "tmle contract does not identify a treatment variable"
            exit 198
        }
        confirm variable `tmle_treatment'
        confirm numeric variable `tmle_treatment'
        if `nargs' == 1 & "`arg_treatment'" != "`tmle_treatment'" {
            display as error "after tmle the treatment is auto-detected as `tmle_treatment'"
            display as error "  `arg_treatment' is not the fitted treatment; omit it, or specify"
            display as error "  both treatment and propensity score variables explicitly"
            exit 198
        }

        local tmle_psvar ""
        if `_tmle_active' local tmle_psvar "`e(ps_var)'"
        else local tmle_psvar : char _dta[_tmle_ps_var]
        if "`tmle_psvar'" == "" {
            capture confirm variable _tmle_ps
            if _rc == 0 local tmle_psvar "_tmle_ps"
        }
        if "`tmle_psvar'" == "" {
            display as error "tmle contract does not identify a propensity score variable"
            display as error "  expected e(ps_var), _dta[_tmle_ps_var], or _tmle_ps"
            exit 198
        }
        confirm variable `tmle_psvar'
        confirm numeric variable `tmle_psvar'

        if "`samplevar'" != "" {
            capture confirm variable _tmle_esample
            if _rc == 0 {
                quietly replace `samplevar' = 0 ///
                    if `samplevar' & (_tmle_esample != 1 | missing(_tmle_esample))
            }
        }

        if "`covariates'" != "" {
            c_local _psd_covariates "`covariates'"
        }
        else {
            local tmle_covariates ""
            if `_tmle_active' {
                local tmle_covariates "`e(covariates)'"
                if "`tmle_covariates'" == "" local tmle_covariates "`e(tmodel)'"
            }
            else {
                local tmle_covariates : char _dta[_tmle_covariates]
                if "`tmle_covariates'" == "" {
                    local tmle_covariates : char _dta[_tmle_tmodel]
                }
            }
            * RB-03: raw factor-variable terms, as after teffects; balance
            * expands them. Stripping assessed the mean of category codes.
            if "`tmle_covariates'" != "" {
                c_local _psd_covariates "`tmle_covariates'"
            }
        }

        local tmle_estimand "`estimand'"
        if !`_estimand_explicit' {
            if `_tmle_active' local tmle_estimand "`e(estimand)'"
            else local tmle_estimand : char _dta[_tmle_estimand]
        }
        local tmle_estimand = strlower("`tmle_estimand'")
        if "`tmle_estimand'" == "" local tmle_estimand "ate"

        local tmle_method ""
        if `_tmle_active' local tmle_method "`e(method)'"
        else local tmle_method : char _dta[_tmle_method]
        local tmle_contract ""
        if `_tmle_active' local tmle_contract "`e(contract_version)'"
        else local tmle_contract : char _dta[_tmle_contract_version]

        local _sv_levelsof ""
        if "`samplevar'" != "" local _sv_levelsof "if `samplevar'"
        * R-PSD-1: cap the group count before listing the levels.
        local _sv_card ""
        if "`samplevar'" != "" local _sv_card "samplevar(`samplevar')"
        _psdash_validate_levels, cardinality(`tmle_treatment') `_sv_card'
        quietly levelsof `tmle_treatment' `_sv_levelsof', local(_trt_levels)
        local _K : word count `_trt_levels'
        if `_K' < 2 {
            display as error "treatment must have at least 2 levels"
            exit 198
        }
        local _is_binary01 = 0
        if `_K' == 2 {
            local _lev1 : word 1 of `_trt_levels'
            local _lev2 : word 2 of `_trt_levels'
            if ("`_lev1'" == "0" & "`_lev2'" == "1") {
                local _is_binary01 = 1
            }
        }
        if !`_is_binary01' {
            display as error "tmle propensity diagnostics require binary 0/1 treatment"
            exit 198
        }

        c_local _psd_treatment "`tmle_treatment'"
        c_local _psd_psvar "`tmle_psvar'"
        c_local _psd_psvar_auto "0"
        c_local _psd_source "tmle"
        c_local _psd_method "`tmle_method'"
        c_local _psd_contract_version "`tmle_contract'"
        c_local _psd_longitudinal "0"
        c_local _psd_multigroup "0"
        c_local _psd_K "2"
        c_local _psd_levels "0 1"
        c_local _psd_reference "0"
        _psdash_detect_ref01 `reference'
        c_local _psd_estimand "`tmle_estimand'"

        local tmle_wvar "`wvar'"
        local tmle_wvar_auto "0"
        if "`wvar'" == "" {
            if `_tmle_active' local tmle_wvar "`e(weight_var)'"
            else local tmle_wvar : char _dta[_tmle_weight_var]
        }
        if "`tmle_wvar'" != "" {
            confirm variable `tmle_wvar'
            confirm numeric variable `tmle_wvar'
            c_local _psd_wvar "`tmle_wvar'"
            c_local _psd_wvar_auto "0"
        }
        else if "`getwvar'" != "" {
            local wt_storage "_psdash_wt"
            local wt_fixed = 1
            if "`wout'" != "" {
                local wt_storage "`wout'"
                local wt_fixed = 0
            }
            capture confirm variable `wt_storage'
            if _rc == 0 {
                if `wt_fixed' {
                    local _wt_auto : char `wt_storage'[_psdash_auto]
                    if "`_wt_auto'" != "1" {
                        display as error "variable `wt_storage' already exists"
                        display as error "  drop or rename it before using psdash"
                        exit 110
                    }
                }
                drop `wt_storage'
            }

            quietly {
                local _sv ""
                if "`samplevar'" != "" local _sv "& `samplevar'"
                gen double `wt_storage' = .
                if "`tmle_estimand'" == "ate" {
                    replace `wt_storage' = 1 / `tmle_psvar' ///
                        if `tmle_treatment' == 1 & `tmle_psvar' > 0 `_sv'
                    replace `wt_storage' = 1 / (1 - `tmle_psvar') ///
                        if `tmle_treatment' == 0 & `tmle_psvar' < 1 `_sv'
                }
                else if "`tmle_estimand'" == "att" {
                    replace `wt_storage' = 1 ///
                        if `tmle_treatment' == 1 `_sv'
                    replace `wt_storage' = `tmle_psvar' / (1 - `tmle_psvar') ///
                        if `tmle_treatment' == 0 & `tmle_psvar' < 1 `_sv'
                }
                else if "`tmle_estimand'" == "atc" {
                    replace `wt_storage' = (1 - `tmle_psvar') / `tmle_psvar' ///
                        if `tmle_treatment' == 1 & `tmle_psvar' > 0 `_sv'
                    replace `wt_storage' = 1 ///
                        if `tmle_treatment' == 0 `_sv'
                }
            }
            if `wt_fixed' {
                char `wt_storage'[_psdash_auto] 1
            }
            c_local _psd_wvar "`wt_storage'"
            c_local _psd_wvar_auto "1"
        }

        local _psdash_early_success = 1
        exit 498
    }

    * -----------------------------------------------------------------
    * Strategy 1d: Auto-detect from longitudinal ltmle contract state
    * -----------------------------------------------------------------
    local _ltmle_active = inlist("`e(cmd)'", "ltmle", "ltmle_surv")
    if `_ltmle_active' | (`nargs' == 0 & "`psvars'" == "" & ///
            "`_ltmle_saved'" == "1" & "`_tmle_saved'" != "1") {
        * RB-07: verify the ltmle estimation contract with ltmle's own guard.
        local _ltmle_guard "_ltmle_get_context"
        if !`_ltmle_active' local _ltmle_guard "_ltmle_get_context, context(psdash) persisted"
        _psdash_verify_producer ltmle : `_ltmle_guard'
        if "`allowlongitudinal'" == "" {
            display as error "last estimation command is longitudinal ltmle"
            display as error "  pooled psdash subcommands are not run automatically after ltmle"
            display as error "  use {cmd:psdash combined} for longitudinal diagnostics"
            display as error "  or specify treatment and propensity score variables explicitly"
            exit 198
        }

        local ltmle_treatment ""
        if `_ltmle_active' local ltmle_treatment "`e(treatment)'"
        else local ltmle_treatment : char _dta[_ltmle_treatment]
        if "`ltmle_treatment'" == "" {
            display as error "ltmle contract does not identify a treatment variable"
            exit 198
        }
        confirm variable `ltmle_treatment'
        confirm numeric variable `ltmle_treatment'
        if `nargs' == 1 & "`arg_treatment'" != "`ltmle_treatment'" {
            display as error "after ltmle the treatment is auto-detected as `ltmle_treatment'"
            display as error "  `arg_treatment' is not the fitted treatment; omit it, or specify"
            display as error "  both treatment and propensity score variables explicitly"
            exit 198
        }

        local ltmle_period ""
        if `_ltmle_active' local ltmle_period "`e(period)'"
        else local ltmle_period : char _dta[_ltmle_period]
        if "`ltmle_period'" == "" {
            display as error "ltmle contract does not identify a period variable"
            exit 198
        }
        confirm variable `ltmle_period'
        confirm numeric variable `ltmle_period'

        local ltmle_id ""
        if `_ltmle_active' local ltmle_id "`e(id)'"
        else local ltmle_id : char _dta[_ltmle_id]
        if "`ltmle_id'" != "" {
            confirm variable `ltmle_id'
        }

        local ltmle_psvar ""
        if `_ltmle_active' local ltmle_psvar "`e(ps_var)'"
        else local ltmle_psvar : char _dta[_ltmle_ps_var]
        if "`ltmle_psvar'" != "" {
            confirm variable `ltmle_psvar'
            confirm numeric variable `ltmle_psvar'
        }

        * I4: e() alone for active estimates, _dta[] alone when persisted.
        local ltmle_wvar "`wvar'"
        if "`wvar'" == "" {
            if `_ltmle_active' local ltmle_wvar "`e(weight_var)'"
            else local ltmle_wvar : char _dta[_ltmle_weight_var]
        }
        if "`ltmle_wvar'" != "" {
            confirm variable `ltmle_wvar'
            confirm numeric variable `ltmle_wvar'
        }

        if "`samplevar'" != "" {
            capture confirm variable _ltmle_esample
            if _rc == 0 {
                quietly replace `samplevar' = 0 ///
                    if `samplevar' & (_ltmle_esample != 1 | missing(_ltmle_esample))
            }
        }

        if "`covariates'" != "" {
            c_local _psd_covariates "`covariates'"
        }
        else {
            local ltmle_covariates ""
            local ltmle_baseline ""
            if `_ltmle_active' {
                local ltmle_covariates "`e(covariates)'"
                local ltmle_baseline "`e(baseline)'"
            }
            else local ltmle_covariates : char _dta[_ltmle_tmodel]
            local ltmle_covariates "`ltmle_covariates' `ltmle_baseline'"
            local ltmle_covariates : list uniq ltmle_covariates
            if "`ltmle_covariates'" != "" {
                _psdash_strip_fv `"`ltmle_covariates'"'
                c_local _psd_covariates "`_psd_stripped_covars'"
            }
        }

        * D3: as for msm/tte, the producer's regime weight fixes the estimand.
        * An explicit estimand() that disagrees cannot relabel it; it is
        * honoured only with user-supplied weights (wvar()).
        local ltmle_estimand ""
        if `_ltmle_active' local ltmle_estimand "`e(estimand)'"
        else local ltmle_estimand : char _dta[_ltmle_estimand]
        local ltmle_estimand = strlower("`ltmle_estimand'")
        if "`ltmle_estimand'" == "" local ltmle_estimand "ate"
        if `_estimand_explicit' & "`estimand'" != "`ltmle_estimand'" {
            if "`wvar'" == "" {
                display as error "estimand(`estimand') does not match the ltmle contract estimand (`ltmle_estimand')"
                display as error "  longitudinal diagnostics use the producer's weights and cannot change the estimand"
                exit 198
            }
            local ltmle_estimand "`estimand'"
        }

        local ltmle_regime ""
        if `_ltmle_active' local ltmle_regime "`e(regime)'"
        else local ltmle_regime : char _dta[_ltmle_regime]
        local ltmle_contract ""
        if `_ltmle_active' local ltmle_contract "`e(contract_version)'"
        else local ltmle_contract : char _dta[_ltmle_contract_version]
        local ltmle_method ""
        if `_ltmle_active' local ltmle_method "`e(method)'"
        else local ltmle_method : char _dta[_ltmle_method]

        c_local _psd_treatment "`ltmle_treatment'"
        c_local _psd_psvar "`ltmle_psvar'"
        c_local _psd_psvar_auto "0"
        c_local _psd_wvar "`ltmle_wvar'"
        c_local _psd_wvar_auto "0"
        c_local _psd_source "ltmle"
        c_local _psd_method "`ltmle_method'"
        c_local _psd_contract_version "`ltmle_contract'"
        c_local _psd_longitudinal "1"
        c_local _psd_id "`ltmle_id'"
        c_local _psd_period "`ltmle_period'"
        c_local _psd_regime "`ltmle_regime'"
        c_local _psd_multigroup "0"
        c_local _psd_K "2"
        c_local _psd_levels "0 1"
        c_local _psd_reference "0"
        _psdash_detect_ref01 `reference'
        c_local _psd_estimand "`ltmle_estimand'"
        local _psdash_early_success = 1
        exit 498
    }

    * -----------------------------------------------------------------
    * Strategy 2: Auto-detect from teffects
    * -----------------------------------------------------------------
    if "`e(cmd)'" == "teffects" {
        * RB-05: restrict every automatic diagnostic to the estimation sample.
        * teffects may fit on a strict subset of the data (if/in restriction or
        * observations dropped for missing covariates); diagnosing the full dataset
        * silently contaminates overlap/balance/weights/support with observations the
        * fitted estimator never used. Intersect the caller's touse with e(sample)
        * here, before treatment-level discovery, PS prediction, or weight generation,
        * so every panel that re-detects lands on one common estimation sample.
        if "`samplevar'" != "" {
            quietly count if `samplevar'
            local _psd_n_before = r(N)
            quietly replace `samplevar' = 0 if `samplevar' & !e(sample)
            quietly count if `samplevar'
            local _psd_n_after = r(N)
            c_local _psd_n_estimation "`_psd_n_after'"
            c_local _psd_n_excluded = `_psd_n_before' - `_psd_n_after'
        }

        * Parse treatment and covariates from e(cmdline)
        * teffects cmdline format: teffects <subcmd> (outcome [omodel]) (treatment covars [tmodel]) [, options]
        local cmdline "`e(cmdline)'"

        * Find the treatment model equation (second parenthesized group)
        * Count parens to find second group
        local paren_depth = 0
        local group_num = 0
        local tmodel_start = 0
        local tmodel_end = 0

        local len = strlen("`cmdline'")
        forvalues pos = 1/`len' {
            local ch = substr("`cmdline'", `pos', 1)
            if "`ch'" == "(" {
                local paren_depth = `paren_depth' + 1
                if `paren_depth' == 1 {
                    local group_num = `group_num' + 1
                    if `group_num' == 2 {
                        local tmodel_start = `pos' + 1
                    }
                }
            }
            if "`ch'" == ")" {
                if `paren_depth' == 1 & `group_num' == 2 {
                    local tmodel_end = `pos' - 1
                }
                local paren_depth = `paren_depth' - 1
            }
        }

        if `tmodel_start' > 0 & `tmodel_end' >= `tmodel_start' {
            local tmodel_len = `tmodel_end' - `tmodel_start' + 1
            local tmodel_contents = substr("`cmdline'", `tmodel_start', `tmodel_len')

            * First token is treatment variable. Parse on the comma too, so a
            * constant-only model "(treat, logit)" does not glue it to the name.
            gettoken typed_treatment te_covars : tmodel_contents, parse(" ,")
            * e(cmdline) retains abbreviations. A new column may now have
            * that exact name, even though a different treatment was fitted.
            local te_treatment "`e(tvar)'"
            if "`te_treatment'" == "" {
                display as error "teffects did not identify its fitted treatment"
                exit 198
            }
            confirm numeric variable `te_treatment', exact
            c_local _psd_treatment "`te_treatment'"
            * A lone positional variable cannot redirect auto-detection; one
            * that is not the fitted treatment would be silently ignored.
            if `nargs' == 1 & "`arg_treatment'" != "`te_treatment'" {
                display as error "after teffects the treatment is auto-detected as `te_treatment'"
                display as error "  `arg_treatment' is not the fitted treatment; omit it, or specify"
                display as error "  both treatment and propensity score variables explicitly"
                exit 198
            }

            * Remaining tokens are covariates (strip trailing model spec like ", logit")
            * Remove everything after a comma (model specification)
            local comma_pos = strpos("`te_covars'", ",")
            if `comma_pos' > 0 {
                local te_covars = substr("`te_covars'", 1, `comma_pos' - 1)
            }
            local te_covars = strtrim("`te_covars'")

            * Guard: only predict PS for teffects subcommands that produce one.
            * It comes before the covariates: advice to give covariates() cannot
            * help after a subcommand that is refused anyway.
            local te_subcmd = e(subcmd)
            * RB-04: teffects psmatch is a matching estimator, not an IPW estimator.
            * It exposes no `predict, ps` (predict,ps -> r(322); with an if qualifier
            * -> r(101)), so the old code accepted psmatch and then died with a cryptic
            * downstream error. Worse, repairing predict alone would generate ordinary
            * IPTW weights and diagnose a DIFFERENT design than the matched sample the
            * user fitted. psdash has no matched-design diagnostics, so fail closed with
            * an explicit unsupported-estimator error rather than diagnose the wrong thing.
            if "`te_subcmd'" == "psmatch" {
                display as error "teffects psmatch is not supported by psdash auto-detection"
                display as error "  psmatch produces a matched design (nearest-neighbour on the"
                display as error "  propensity score), not inverse-probability weights, and teffects"
                display as error "  exposes no propensity-score prediction for it. Matched-design"
                display as error "  diagnostics are not implemented. To diagnose the propensity model,"
                display as error "  fit it explicitly (e.g. teffects ipw, logit, or probit) and pass"
                display as error "  the PS variable directly:"
                display as error "    psdash overlap `te_treatment' ps_var"
                exit 198
            }
            if !inlist("`te_subcmd'", "ipw", "ipwra", "aipw") {
                display as error "teffects `te_subcmd' does not produce a propensity score"
                display as error "  provide psvar explicitly, e.g.: psdash overlap `te_treatment' ps_var"
                exit 198
            }

            if "`covariates'" != "" {
                c_local _psd_covariates "`covariates'"
            }
            else if "`te_covars'" != "" {
                * RB-03: raw factor-variable treatment-model terms; balance expands.
                _psdash_detect_rhs `"`te_covars'"' teffects
                c_local _psd_covariates "`_psd_rhs'"
            }

            * --- Multi-group detection for teffects ---
            local _sv_levelsof ""
            if "`samplevar'" != "" local _sv_levelsof "if `samplevar'"
            * R-PSD-1: cap the group count before listing the levels.
            local _sv_card ""
            if "`samplevar'" != "" local _sv_card "samplevar(`samplevar')"
            _psdash_validate_levels, cardinality(`te_treatment') `_sv_card'
            quietly levelsof `te_treatment' `_sv_levelsof', local(_trt_levels)
            local _K : word count `_trt_levels'

            * I5: an if/in restriction that removes whole arms leaves predict
            * returning PS columns of the full-arm model; the reduced sample's
            * "P(A=1|X)" no longer partitions it. Mirror the mlogit refusal.
            if `_K' >= 2 & !missing(e(k_levels)) & `_K' != e(k_levels) {
                display as error "the diagnostic sample has `_K' treatment levels (`_trt_levels'), but teffects fitted `=e(k_levels)'"
                display as error "  diagnostics on a reduced-arm teffects sample are not supported;"
                display as error "  refit teffects on the arms to diagnose"
                exit 198
            }
            * Recoding 1/2 to 0/1 leaves tlevel(1) valid but reverses
            * which observations receive that fitted probability.
            local _te_levels "`e(tlevels)'"
            if `_K' >= 2 & !(`: list _trt_levels === _te_levels') {
                display as error "treatment levels differ from the fitted teffects levels"
                display as error "  refit teffects on the arms to diagnose"
                exit 198
            }

            if `_K' < 2 {
                if `_K' == 0 {
                    c_local _psd_multigroup "0"
                    c_local _psd_treatment "`te_treatment'"
                    c_local _psd_K "0"
                    c_local _psd_levels ""
                    c_local _psd_reference ""
                    c_local _psd_psvar ""
                    c_local _psd_psvar_auto "0"
                    if "`estimand'" == "" local estimand "ate"
                    c_local _psd_estimand "`estimand'"
                    c_local _psd_source "teffects"
                    local _psdash_early_success = 1
                    exit 498
                }
                display as error "treatment must have at least 2 levels"
                exit 198
            }

            * Determine if this is a classic binary 0/1 case
            local _is_binary01 = 0
            if `_K' == 2 {
                local _lev1 : word 1 of `_trt_levels'
                local _lev2 : word 2 of `_trt_levels'
                if ("`_lev1'" == "0" & "`_lev2'" == "1") {
                    local _is_binary01 = 1
                }
            }

            if !`_is_binary01' {
                _psdash_validate_levels, levels(`_trt_levels')
            }

            c_local _psd_K "`_K'"
            c_local _psd_levels "`_trt_levels'"

            * Reference group
            if "`reference'" != "" {
                local _ref_found = 0
                foreach _lv of local _trt_levels {
                    if "`reference'" == "`_lv'" local _ref_found = 1
                }
                if !`_ref_found' {
                    display as error "reference(`reference') is not a treatment level"
                    display as error "  treatment levels: `_trt_levels'"
                    exit 198
                }
                c_local _psd_reference "`reference'"
            }
            else {
                local _ref_default : word 1 of `_trt_levels'
                c_local _psd_reference "`_ref_default'"
            }

            if `_is_binary01' {
                c_local _psd_multigroup "0"
                _psdash_detect_ref01 `reference'

                * Generate PS from teffects postestimation (binary path)
                local ps_storage "_psdash_ps"
                local ps_fixed = 1
                if "`psout'" != "" {
                    local ps_storage "`psout'"
                    local ps_fixed = 0
                }
                capture confirm variable `ps_storage'
                if _rc == 0 {
                    if `ps_fixed' {
                        local _psd_auto : char `ps_storage'[_psdash_auto]
                        if "`_psd_auto'" != "1" {
                            display as error "variable `ps_storage' already exists"
                            display as error "  drop or rename it before using psdash"
                            exit 110
                        }
                    }
                    drop `ps_storage'
                }
                * teffects' default predict, ps is for the base treatment
                * level; psdash binary formulas require P(A=1|X).
                if "`samplevar'" != "" {
                    quietly predict double `ps_storage' if `samplevar', ps tlevel(1)
                }
                else {
                    quietly predict double `ps_storage', ps tlevel(1)
                }
                if `ps_fixed' {
                    char `ps_storage'[_psdash_auto] 1
                }
                c_local _psd_psvar "`ps_storage'"
                c_local _psd_psvar_auto "1"
            }
            else {
                c_local _psd_multigroup "1"

                * Multi-valued teffects: generate per-level PS columns
                * Use predict with tlevel() in a loop
                local _ps_first ""
                foreach _lv of local _trt_levels {
                    * A tempvar prefix does not reserve the suffixed names.
                    * Only a prior fixed-name output is eligible for reuse.
                    local _ps_name "_psdash_ps_`_lv'"
                    if "`psout'" != "" local _ps_name "`psout'_`_lv'"
                    if "`_ps_name'" == "`wout'" {
                        display as error "wout() conflicts with the prediction for level `_lv'"
                        exit 110
                    }
                    capture confirm variable `_ps_name'
                    if _rc == 0 {
                        local _ps_auto_chk : char `_ps_name'[_psdash_auto]
                        if "`psout'" != "" | "`_ps_auto_chk'" != "1" {
                            display as error "variable `_ps_name' already exists"
                            display as error "  drop or rename it before using psdash"
                            exit 110
                        }
                        drop `_ps_name'
                    }
                    if "`samplevar'" != "" {
                        quietly predict double `_ps_name' if `samplevar', ps tlevel(`_lv')
                    }
                    else {
                        quietly predict double `_ps_name', ps tlevel(`_lv')
                    }
                    local _te_pslist "`_te_pslist' `_ps_name'"
                    * Publish each successful prediction immediately so the
                    * caller can clean up even if a later arm fails.
                    if "`psout'" != "" c_local _psd_owned_ps "`_te_pslist'"
                    else char `_ps_name'[_psdash_auto] 1
                    c_local _psd_ps_`_lv' "`_ps_name'"
                    if "`_ps_first'" == "" local _ps_first "`_ps_name'"
                }
                c_local _psd_psvar "`_ps_first'"
                c_local _psd_psvar_auto "1"
            }

            * Auto-detect estimand from teffects only when not explicitly set by caller
            if !`_estimand_explicit' & "`e(stat)'" != "" {
                local te_stat = strlower("`e(stat)'")
                if "`te_stat'" == "atet" local estimand "att"
                else if "`te_stat'" == "atc" local estimand "atc"
                * psdash's 0/1 formulas fix level 1 as treated. teffects
                * control(1) makes level 0 the treated arm, so its ATET target
                * population is psdash's ATC (and vice versa).
                if `_is_binary01' & "`e(control)'" == "1" & ///
                        inlist("`estimand'", "att", "atc") {
                    local estimand = cond("`estimand'" == "att", "atc", "att")
                    display as text "note: teffects control(1) treats level 0 as treated;" ///
                        " teffects `te_stat' is psdash estimand `estimand'" ///
                        " (level 1 = treated in psdash)"
                }
            }
            * Default to ate if still unset after auto-detection
            if "`estimand'" == "" local estimand "ate"

            * RB-06: atc is not uniquely defined for a multi-valued treatment (K>2).
            * Reject rather than return generalized ATE weights under an atc label.
            if "`estimand'" == "atc" & `_K' > 2 {
                display as error "estimand(atc) is not uniquely defined for a multi-valued treatment (K=`_K')"
                display as error "  atc targets a single control population; with K>2 arms there is no"
                display as error "  unique control arm. Fit a binary contrast, or use estimand(att)"
                display as error "  with reference() to target a named arm."
                exit 198
            }

            * D1: teffects atet targets the e(treated) arm, contrasted with the
            * e(control) arm. psdash's non-0/1 formulas take reference() as the
            * control arm when K=2 and as the ATT target arm when K>2, so the
            * smallest-level default reweights toward the wrong population.
            * Take the arm from the fit; refuse a reference() that contradicts
            * an estimand read from e(stat). (0/1 is mapped above.)
            if !`_is_binary01' & "`estimand'" == "att" & ///
                    strlower("`e(stat)'") == "atet" {
                if `_K' == 2 local _te_target = e(control)
                else local _te_target = e(treated)
                local _te_target_ok : list _te_target in _trt_levels
                if missing(`_te_target') | !`_te_target_ok' {
                    display as error "teffects atet: cannot map e(treated)/e(control) onto the treatment levels (`_trt_levels')"
                    display as error "  specify estimand() and reference() explicitly"
                    exit 198
                }
                local _te_role = cond(`_K' == 2, "control arm e(control)", "ATET target arm e(treated)")
                if "`reference'" == "" {
                    local reference "`_te_target'"
                    c_local _psd_reference "`reference'"
                }
                else if "`reference'" != "`_te_target'" & !`_estimand_explicit' {
                    display as error "reference(`reference') contradicts the teffects atet fit"
                    display as error "  its `_te_role' is `_te_target'; omit reference(), or give"
                    display as error "  estimand() explicitly to diagnose a different target"
                    exit 198
                }
            }

            * D5: carry the fit's sampling weight into the auto-generated weight.
            * pweight/iweight multiply the IPW weight. An fweight is a row count,
            * not a weight to multiply (the ESS and Ns would be wrong), so it is
            * refused unless the caller supplies the analysis weight.
            local _te_wtype "`e(wtype)'"
            local _te_wexp ""
            if "`_te_wtype'" != "" {
                local _te_wexp = strtrim(subinstr(`"`e(wexp)'"', "=", "", 1))
            }
            local _te_genwt = "`getwvar'" != "" | ///
                ("`consumewvar'" != "" & "`_te_wtype'" != "")
            if `_te_genwt' & "`wvar'" == "" & "`_te_wtype'" != "" {
                if !inlist("`_te_wtype'", "pweight", "iweight") {
                    display as error "teffects was fitted with [`_te_wtype'=`_te_wexp']"
                    display as error "  psdash cannot fold a `_te_wtype' into its auto-generated weights;"
                    display as error "  expand the data, or supply the analysis weight with wvar()"
                    exit 198
                }
            }

            * Try to get weights from teffects ipw
            if `_te_genwt' & inlist("`te_subcmd'", "ipw", "ipwra", "aipw") {
                if "`wvar'" != "" {
                    c_local _psd_wvar "`wvar'"
                    c_local _psd_wvar_auto "0"
                }
                else {
                    if !`_is_binary01' {
                        _psdash_detect_mgwt, treatment(`te_treatment') ///
                            levels(`_trt_levels') estimand(`estimand') ///
                            reference(`reference') pslist(`_te_pslist') ///
                            wout(`wout') samplevar(`samplevar')
                        if "`_te_wexp'" != "" {
                            quietly replace `_mgwt_storage' = ///
                                `_mgwt_storage' * (`_te_wexp')
                        }
                        c_local _psd_wvar "`_mgwt_storage'"
                        c_local _psd_wvar_auto "1"
                    }
                    else {
                    * Auto-generate binary weights from PS (guard PS=0 and PS=1)
                    local wt_storage "_psdash_wt"
                    local wt_fixed = 1
                    if "`wout'" != "" {
                        local wt_storage "`wout'"
                        local wt_fixed = 0
                    }
                    capture confirm variable `wt_storage'
                    if _rc == 0 {
                        if `wt_fixed' {
                            local _wt_auto : char `wt_storage'[_psdash_auto]
                            if "`_wt_auto'" != "1" {
                                display as error "variable `wt_storage' already exists"
                                display as error "  drop or rename it before using psdash"
                                exit 110
                            }
                        }
                        drop `wt_storage'
                    }
                    quietly {
                        local _sv ""
                        if "`samplevar'" != "" local _sv "& `samplevar'"
                        gen double `wt_storage' = .

                            * Binary 0/1: use legacy formulas
                            if "`estimand'" == "ate" {
                                replace `wt_storage' = 1 / `ps_storage' ///
                                    if `te_treatment' == 1 & `ps_storage' > 0 `_sv'
                                replace `wt_storage' = 1 / (1 - `ps_storage') ///
                                    if `te_treatment' == 0 & `ps_storage' < 1 `_sv'
                            }
                            else if "`estimand'" == "att" {
                                replace `wt_storage' = 1 ///
                                    if `te_treatment' == 1 `_sv'
                                replace `wt_storage' = `ps_storage' / (1 - `ps_storage') ///
                                    if `te_treatment' == 0 & `ps_storage' < 1 `_sv'
                            }
                            else if "`estimand'" == "atc" {
                                replace `wt_storage' = (1 - `ps_storage') / `ps_storage' ///
                                    if `te_treatment' == 1 & `ps_storage' > 0 `_sv'
                                replace `wt_storage' = 1 ///
                                    if `te_treatment' == 0 `_sv'
                            }
                            if "`_te_wexp'" != "" {
                                replace `wt_storage' = `wt_storage' * (`_te_wexp')
                            }
                    }
                    if `wt_fixed' {
                        char `wt_storage'[_psdash_auto] 1
                    }
                    c_local _psd_wvar "`wt_storage'"
                    c_local _psd_wvar_auto "1"
                    }
                }
            }
            else if "`wvar'" != "" {
                c_local _psd_wvar "`wvar'"
                c_local _psd_wvar_auto "0"
            }

            if `_te_genwt' & "`wvar'" == "" & "`_te_wexp'" != "" {
                display as text "note: auto-generated weights include the teffects" ///
                    " sampling weight [`_te_wtype'=`_te_wexp']"
            }
            c_local _psd_estimand "`estimand'"
            c_local _psd_source "teffects"
            local _psdash_early_success = 1
            exit 498
        }
        else {
            display as error "unable to parse teffects command line"
            exit 198
        }
    }

    * -----------------------------------------------------------------
    * Strategy 3: Auto-detect from logit/probit/mlogit
    * -----------------------------------------------------------------
    if inlist("`e(cmd)'", "logit", "probit", "logistic") {
        * Built-in estimation contexts obey the same sample contract as
        * teffects: diagnostics may not silently include observations that the
        * fitted propensity model excluded.
        if "`samplevar'" != "" {
            quietly count if `samplevar'
            local _psd_n_before = r(N)
            quietly replace `samplevar' = 0 if `samplevar' & !e(sample)
            quietly count if `samplevar'
            local _psd_n_after = r(N)
            c_local _psd_n_estimation "`_psd_n_after'"
            c_local _psd_n_excluded = `_psd_n_before' - `_psd_n_after'
        }

        local est_treatment "`e(depvar)'"

        * Treatment from estimation
        if "`arg_treatment'" != "" {
            c_local _psd_treatment "`arg_treatment'"
        }
        else {
            c_local _psd_treatment "`est_treatment'"
        }

        * PS variable: must be explicitly provided (user ran predict already)
        if "`arg_psvar'" != "" {
            c_local _psd_psvar "`arg_psvar'"
            c_local _psd_psvar_auto "0"
        }
        else if `nargs' == 1 {
            * Single arg could be psvar if treatment is auto-detected
            if "`arg_treatment'" == "`est_treatment'" {
                display as error "after logit/probit, specify the propensity score variable"
                display as error "  treatment is already auto-detected as `est_treatment'"
                display as error "  e.g., {cmd:psdash overlap ps_varname}"
                exit 198
            }
            c_local _psd_treatment "`est_treatment'"
            c_local _psd_psvar "`arg_treatment'"
            c_local _psd_psvar_auto "0"
            * The one positional argument is the user's predicted score.
            * Validate it on the requested part of the estimation sample.
            local _sv_cond "1"
            if "`samplevar'" != "" local _sv_cond "`samplevar'"
            quietly count if `_sv_cond' & !missing(`arg_treatment') ///
                & !inrange(`arg_treatment', 0, 1)
            if r(N) > 0 {
                display as error "propensity scores must be in [0,1]"
                exit 198
            }
        }
        else {
            display as error "after logit/probit, specify the propensity score variable"
            display as error "  e.g., {cmd:psdash overlap `est_treatment' ps_varname}"
            exit 198
        }

        * Covariates from estimation command
        if "`covariates'" != "" {
            c_local _psd_covariates "`covariates'"
        }
        else {
            * Parse RHS from e(cmdline): "<cmd> depvar x1 x2 x3 [if] [in] [wt] [, opts]"
            _psdash_detect_rhs `"`e(cmdline)'"'
            local rhs `"`_psd_rhs'"'
            if "`rhs'" != "" {
                * RB-03: pass the raw factor-variable RHS through; psdash_balance
                * expands i./c./## into design columns. Stripping here collapsed
                * factors to integer codes and discarded interactions.
                c_local _psd_covariates "`rhs'"
            }
        }

        * Weights
        if "`wvar'" != "" {
            c_local _psd_wvar "`wvar'"
            c_local _psd_wvar_auto "0"
        }
        * D5: the caller builds its IPW weight from the PS and never sees the
        * fit's sampling weight, so a weighted fit gets its weight built here.
        local _lg_build = "`wvar'" == "" & ("`getwvar'" != "" | "`consumewvar'" != "")
        _psdash_detect_fitwt, cmd(`e(cmd)') wtype(`e(wtype)') ///
            wexp(`"`e(wexp)'"') build(`_lg_build')
        local _lg_wexp "`_psd_fitwexp'"
        local _lg_wtype "`e(wtype)'"

        * Binary 0/1 from logit/probit. logit treats every nonzero outcome
        * as 1, but psdash's formulas test treatment == 1, so a treatment
        * coded e.g. 0/2 cannot be mapped onto them: refuse it.
        local _lg_trt "`est_treatment'"
        if "`arg_treatment'" != "" & "`arg_psvar'" != "" local _lg_trt "`arg_treatment'"
        local _sv_levelsof ""
        if "`samplevar'" != "" local _sv_levelsof "if `samplevar'"
        * R-PSD-1: cap the group count before listing the levels.
        local _sv_card ""
        if "`samplevar'" != "" local _sv_card "samplevar(`samplevar')"
        _psdash_validate_levels, cardinality(`_lg_trt') `_sv_card'
        quietly levelsof `_lg_trt' `_sv_levelsof', local(_lg_levels)
        foreach _lv of local _lg_levels {
            if !inlist("`_lv'", "0", "1") {
                display as error "after `e(cmd)', the treatment `_lg_trt' must be coded 0/1"
                display as error "  levels in the diagnostic sample: `_lg_levels'"
                display as error "  recode it, e.g. {cmd:gen byte t = (`_lg_trt' != 0)}, and refit"
                exit 198
            }
        }
        c_local _psd_multigroup "0"
        c_local _psd_K "2"
        c_local _psd_levels "0 1"
        c_local _psd_reference "0"
        _psdash_detect_ref01 `reference'

        if "`estimand'" == "" local estimand "ate"
        if "`_lg_wexp'" != "" {
            local _lg_ps "`arg_psvar'"
            if "`_lg_ps'" == "" local _lg_ps "`arg_treatment'"
            _psdash_detect_binwt, treatment(`_lg_trt') ps(`_lg_ps') ///
                estimand(`estimand') wexp(`_lg_wexp') wout(`wout') ///
                samplevar(`samplevar')
            c_local _psd_wvar "`_bin_wt_storage'"
            c_local _psd_wvar_auto "1"
            display as text "note: auto-generated weights include the `e(cmd)'" ///
                " sampling weight [`_lg_wtype'=`_lg_wexp']"
        }
        c_local _psd_estimand "`estimand'"
        c_local _psd_source "estimation"
        local _psdash_early_success = 1
        exit 498
    }

    * -----------------------------------------------------------------
    * Strategy 3b: Auto-detect from mlogit (multi-group)
    * -----------------------------------------------------------------
    if "`e(cmd)'" == "mlogit" {
        if "`samplevar'" != "" {
            quietly count if `samplevar'
            local _psd_n_before = r(N)
            quietly replace `samplevar' = 0 if `samplevar' & !e(sample)
            quietly count if `samplevar'
            local _psd_n_after = r(N)
            c_local _psd_n_estimation "`_psd_n_after'"
            c_local _psd_n_excluded = `_psd_n_before' - `_psd_n_after'
        }

        local est_treatment "`e(depvar)'"
        local _K = e(k_out)

        if "`arg_treatment'" != "" {
            c_local _psd_treatment "`arg_treatment'"
        }
        else {
            c_local _psd_treatment "`est_treatment'"
        }

        * For mlogit, user must provide psvars() with K PS variables
        if "`psvars'" == "" & "`arg_psvar'" == "" {
            display as error "after mlogit, specify psvars() with `_K' PS variables (one per level)"
            display as error "  e.g., {cmd:predict ps1 ps2 ps3, pr}"
            display as error "  {cmd:psdash overlap `est_treatment' , psvars(ps1 ps2 ps3)}"
            exit 198
        }
        * D5: as for logit/probit, fold the fit's sampling weight into the
        * weight psdash builds (an fweight is refused).
        local _ml_build = "`wvar'" == "" & ("`getwvar'" != "" | "`consumewvar'" != "")
        _psdash_detect_fitwt, cmd(mlogit) wtype(`e(wtype)') ///
            wexp(`"`e(wexp)'"') build(`_ml_build')
        local _ml_wexp "`_psd_fitwexp'"
        local _ml_wtype "`e(wtype)'"

        * Covariates
        if "`covariates'" != "" {
            c_local _psd_covariates "`covariates'"
        }
        else {
            _psdash_detect_rhs `"`e(cmdline)'"'
            local rhs `"`_psd_rhs'"'
            if "`rhs'" != "" {
                * RB-03: raw factor-variable RHS; balance expands the design.
                c_local _psd_covariates "`rhs'"
            }
        }

        * Discover treatment levels
        local _sv_levelsof ""
        if "`samplevar'" != "" local _sv_levelsof "if `samplevar'"
        local _trt_var "`est_treatment'"
        if "`arg_treatment'" != "" local _trt_var "`arg_treatment'"
        * R-PSD-1: cap the group count before listing the levels.
        local _sv_card ""
        if "`samplevar'" != "" local _sv_card "samplevar(`samplevar')"
        _psdash_validate_levels, cardinality(`_trt_var') `_sv_card'
        quietly levelsof `_trt_var' `_sv_levelsof', local(_trt_levels)

        _psdash_validate_levels, levels(`_trt_levels')
        * A recode can preserve the group count while changing which arm
        * receives each predicted probability. Check the fitted codes too.
        local _idx = 0
        foreach _lv of local _trt_levels {
            local ++_idx
            if `_lv' != el(e(out), 1, `_idx') {
                display as error "treatment levels differ from the fitted mlogit outcomes"
                display as error "  refit mlogit on the arms to diagnose"
                exit 198
            }
        }
        * An mlogit treatment coded 0/1 follows the same reference() rule as
        * every other 0/1 route.
        if "`_trt_levels'" == "0 1" & `_K' == 2 {
            _psdash_detect_ref01 `reference'
            * A 0/1 treatment is the binary design whichever command fitted
            * it: report it exactly as the manual route does (multigroup 0,
            * PS slot = P(A=1|X)), so r() does not depend on the estimator.
            c_local _psd_multigroup "0"
            c_local _psd_K "2"
            c_local _psd_levels "0 1"
            c_local _psd_reference "0"
            local _n_psv : word count `psvars'
            local _sv_cond "1"
            if "`samplevar'" != "" local _sv_cond "`samplevar'"
            if `_n_psv' == 1 {
                quietly count if `_sv_cond' & !missing(`psvars') ///
                    & (`psvars' < 0 | `psvars' > 1)
                if r(N) > 0 {
                    display as error "propensity scores must be in [0,1]"
                    exit 198
                }
                c_local _psd_psvar "`psvars'"
                local _ml_ps01 "`psvars'"
            }
            else if `_n_psv' == 2 {
                local _sample_opt ""
                if "`samplevar'" != "" local _sample_opt "samplevar(`samplevar')"
                _psdash_validate_psvars `psvars', levels(`_trt_levels') ///
                    k(2) `_sample_opt'
                c_local _psd_ps_0 "`r(ps_0)'"
                c_local _psd_ps_1 "`r(ps_1)'"
                c_local _psd_psvar "`r(ps_1)'"
                local _ml_ps01 "`r(ps_1)'"
            }
            else if `_n_psv' > 2 {
                display as error "psvars() takes 1 or 2 variables for a binary 0/1 treatment"
                display as error "  with 2, order them by treatment level: P(A=0|X) then P(A=1|X)"
                display as error "  psvars provided: `_n_psv'"
                exit 198
            }
            else {
                c_local _psd_psvar "`arg_psvar'"
                local _ml_ps01 "`arg_psvar'"
            }
            c_local _psd_psvar_auto "0"
            if "`wvar'" != "" {
                c_local _psd_wvar "`wvar'"
                c_local _psd_wvar_auto "0"
            }
            if "`estimand'" == "" local estimand "ate"
            if "`_ml_wexp'" != "" {
                _psdash_detect_binwt, treatment(`_trt_var') ps(`_ml_ps01') ///
                    estimand(`estimand') wexp(`_ml_wexp') wout(`wout') ///
                    samplevar(`samplevar')
                c_local _psd_wvar "`_bin_wt_storage'"
                c_local _psd_wvar_auto "1"
                display as text "note: auto-generated weights include the mlogit" ///
                    " sampling weight [`_ml_wtype'=`_ml_wexp']"
            }
            c_local _psd_estimand "`estimand'"
            c_local _psd_source "estimation"
            local _psdash_early_success = 1
            exit 498
        }

        c_local _psd_multigroup "1"
        c_local _psd_K "`_K'"
        c_local _psd_levels "`_trt_levels'"

        * Reference group
        if "`reference'" != "" {
            local _ref_found = 0
            foreach _lv of local _trt_levels {
                if "`reference'" == "`_lv'" local _ref_found = 1
            }
            if !`_ref_found' {
                display as error "reference(`reference') is not a treatment level"
                display as error "  treatment levels: `_trt_levels'"
                exit 198
            }
            c_local _psd_reference "`reference'"
        }
        else {
            local _ref_default : word 1 of `_trt_levels'
            c_local _psd_reference "`_ref_default'"
        }

        * Set PS variables
        if "`psvars'" != "" {
            local _sample_opt ""
            if "`samplevar'" != "" local _sample_opt "samplevar(`samplevar')"
            _psdash_validate_psvars `psvars', levels(`_trt_levels') ///
                k(`_K') `_sample_opt'
            local _mg_pslist ""
            foreach _lv of local _trt_levels {
                c_local _psd_ps_`_lv' "`r(ps_`_lv')'"
                local _mg_pslist "`_mg_pslist' `r(ps_`_lv')'"
            }
            c_local _psd_psvar "`r(first_psvar)'"
            c_local _psd_psvar_auto "0"
        }
        else if "`arg_psvar'" != "" {
            c_local _psd_psvar "`arg_psvar'"
            c_local _psd_psvar_auto "0"
        }

        if "`estimand'" == "" local estimand "ate"
        * RB-06: atc has no unique control arm once K>2 (as in Strategies 1/2).
        if "`estimand'" == "atc" & `_K' > 2 {
            display as error "estimand(atc) is not uniquely defined for a multi-valued treatment (K=`_K')"
            display as error "  use estimand(att) with reference() to target a named arm"
            exit 198
        }

        * Weights: explicit, or generated from the per-level PS like the
        * manual and teffects routes when the caller asks for one.
        if "`wvar'" != "" {
            c_local _psd_wvar "`wvar'"
            c_local _psd_wvar_auto "0"
        }
        else if ("`getwvar'" != "" | "`_ml_wexp'" != "") & "`_mg_pslist'" != "" {
            _psdash_detect_mgwt, treatment(`_trt_var') ///
                levels(`_trt_levels') estimand(`estimand') ///
                reference(`reference') pslist(`_mg_pslist') ///
                wout(`wout') samplevar(`samplevar')
            if "`_ml_wexp'" != "" {
                quietly replace `_mgwt_storage' = `_mgwt_storage' * (`_ml_wexp')
                display as text "note: auto-generated weights include the mlogit" ///
                    " sampling weight [`_ml_wtype'=`_ml_wexp']"
            }
            c_local _psd_wvar "`_mgwt_storage'"
            c_local _psd_wvar_auto "1"
        }
        else if "`_ml_wexp'" != "" & `_K' == 2 & "`arg_psvar'" != "" {
            _psdash_detect_mgwt, treatment(`_trt_var') ///
                levels(`_trt_levels') estimand(`estimand') ///
                reference(`reference') oneps(`arg_psvar') ///
                wout(`wout') samplevar(`samplevar')
            quietly replace `_mgwt_storage' = `_mgwt_storage' * (`_ml_wexp')
            display as text "note: auto-generated weights include the mlogit" ///
                " sampling weight [`_ml_wtype'=`_ml_wexp']"
            c_local _psd_wvar "`_mgwt_storage'"
            c_local _psd_wvar_auto "1"
        }
        else if "`_ml_wexp'" != "" {
            * Without one PS per level the weight cannot be built per arm; the
            * caller's own weight would drop the sampling weight.
            display as error "mlogit was fitted with [`_ml_wtype'=`_ml_wexp']; give psdash psvars() with one PS per level"
            display as error "  so the auto-generated weights can include it, or supply wvar()"
            exit 198
        }

        c_local _psd_estimand "`estimand'"
        c_local _psd_source "estimation"
        local _psdash_early_success = 1
        exit 498
    }

    * -----------------------------------------------------------------
    * Strategy 4: Partial explicit (treatment only, no estimation context)
    * -----------------------------------------------------------------
    if "`arg_treatment'" != "" & "`arg_psvar'" == "" {
        display as error "specify both treatment variable and propensity score variable"
        display as error "  e.g., {cmd:psdash overlap `arg_treatment' ps_varname}"
        exit 198
    }

    * -----------------------------------------------------------------
    * Nothing detected
    * -----------------------------------------------------------------
    display as error "unable to detect propensity score source"
    display as error "  specify: {cmd:psdash {it:subcmd} treatment psvar}"
    display as error "  or run after: {cmd:teffects}, {cmd:logit}, or {cmd:probit}"
    exit 198

    } // capture noisily
    local rc = _rc
    if `_psdash_early_success' & `rc' == 498 {
        local rc = 0
        return clear
    }
    set varabbrev `_vao'
    if `rc' exit `rc'
end

* File-private helper: auto-generated IPTW weights for a treatment that is not
* coded 0/1 (K=2 arbitrary levels or K>2), keyed to each arm's own PS.
* pslist() holds one PS per level in level order; oneps() is the single
* P(A=second level|X) of a K=2 manual call. Returns the weight variable name
* in the caller's local _mgwt_storage.
capture program drop _psdash_detect_mgwt
program define _psdash_detect_mgwt
    version 16.0
    syntax , TREATment(varname numeric) LEVELS(string) ESTImand(string) ///
        [REFerence(string) PSLIST(varlist numeric) ONEPS(varname numeric) ///
         WOUT(name) SAMPLEvar(varname)]

    local _K : word count `levels'
    local _ref_level "`reference'"
    if "`_ref_level'" == "" local _ref_level : word 1 of `levels'

    local wt_storage "_psdash_wt"
    local wt_fixed = 1
    if "`wout'" != "" {
        local wt_storage "`wout'"
        local wt_fixed = 0
    }
    capture confirm variable `wt_storage'
    if _rc == 0 {
        if `wt_fixed' {
            local _wt_auto : char `wt_storage'[_psdash_auto]
            if "`_wt_auto'" != "1" {
                display as error "variable `wt_storage' already exists"
                display as error "  drop or rename it before using psdash"
                exit 110
            }
        }
        drop `wt_storage'
    }

    local _idx = 1
    foreach _lv of local levels {
        if "`oneps'" != "" {
            local _ownps_`_lv' = cond(`_idx' == 1, "(1 - `oneps')", "`oneps'")
        }
        else local _ownps_`_lv' : word `_idx' of `pslist'
        local ++_idx
    }

    quietly {
        local _sv ""
        if "`samplevar'" != "" local _sv "& `samplevar'"
        gen double `wt_storage' = .
        local _ps_ref "`_ownps_`_ref_level''"
        if `_K' == 2 {
            * RB-06: binary treatment with ARBITRARY levels. reference() is the
            * control arm (default: smallest level); the other level is the
            * treated arm. These reduce to the classic 0/1 formulas.
            local _oth_level ""
            foreach _lv of local levels {
                if "`_lv'" != "`_ref_level'" local _oth_level "`_lv'"
            }
            local _ps_oth "`_ownps_`_oth_level''"
            if "`estimand'" == "ate" {
                replace `wt_storage' = 1 / (`_ps_ref') ///
                    if `treatment' == `_ref_level' & (`_ps_ref') > 0 `_sv'
                replace `wt_storage' = 1 / (`_ps_oth') ///
                    if `treatment' == `_oth_level' & (`_ps_oth') > 0 `_sv'
            }
            else if "`estimand'" == "att" {
                replace `wt_storage' = 1 if `treatment' == `_oth_level' `_sv'
                replace `wt_storage' = (`_ps_oth') / (`_ps_ref') ///
                    if `treatment' == `_ref_level' & (`_ps_ref') > 0 `_sv'
            }
            else if "`estimand'" == "atc" {
                replace `wt_storage' = 1 if `treatment' == `_ref_level' `_sv'
                replace `wt_storage' = (`_ps_ref') / (`_ps_oth') ///
                    if `treatment' == `_oth_level' & (`_ps_oth') > 0 `_sv'
            }
        }
        else if "`estimand'" == "ate" {
            foreach _lv of local levels {
                local _ps_expr "`_ownps_`_lv''"
                replace `wt_storage' = 1 / (`_ps_expr') ///
                    if `treatment' == `_lv' & (`_ps_expr') > 0 `_sv'
            }
        }
        else if "`estimand'" == "att" {
            * ATT: w=1 for the reference arm, P(A=ref|X)/P(A=a|X) otherwise
            foreach _lv of local levels {
                if "`_lv'" == "`_ref_level'" {
                    replace `wt_storage' = 1 if `treatment' == `_lv' `_sv'
                }
                else {
                    local _ps_expr "`_ownps_`_lv''"
                    replace `wt_storage' = (`_ps_ref') / (`_ps_expr') ///
                        if `treatment' == `_lv' & (`_ps_expr') > 0 `_sv'
                }
            }
        }
        else {
            noisily display as error "estimand(`estimand') is not defined for K>2 arms"
            exit 198
        }
    }
    if `wt_fixed' char `wt_storage'[_psdash_auto] 1
    c_local _mgwt_storage "`wt_storage'"
end

* File-private helper: covariate list from an estimation command line
* "<cmd> depvar [rhs] [if] [in] [weight] [, options]". The depvar is split on
* commas as well as blanks, and if/in are recognised whether or not they are
* followed by a blank ("if(x>1)"), so option or qualifier text never lands in
* the covariate list. Returns the RHS in the caller's local _psd_rhs.
capture program drop _psdash_detect_rhs
program define _psdash_detect_rhs, nclass
    version 16.0
    local _vao = c(varabbrev)
    set varabbrev off
    capture noisily {
        args cmdline mode
        if "`mode'" == "teffects" local out "`cmdline'"
        else {
            gettoken cmd cmdline : cmdline, parse(" ,")
            gettoken depvar rhs : cmdline, parse(" ,")
            local out ""
            local stop = 0
            while !`stop' {
                gettoken tok rhs : rhs, parse(" ,[") bind
                if `"`tok'"' == "" | inlist(`"`tok'"', ",", "[") local stop = 1
                else if substr(`"`tok'"', 1, 1) == "[" local stop = 1
                else if inlist(`"`tok'"', "if", "in") local stop = 1
                else if regexm(`"`tok'"', "^(if|in)[(]") local stop = 1
                else local out `"`out' `tok'"'
            }
        }

        * A wildcard, range or abbreviation in e(cmdline) belongs to the
        * data at fit time. Recover its expansion from the fitted treatment
        * equation, never from columns added or reordered since estimation.
        if "`out'" != "" {
            local cols : colnames e(b)
            if "`mode'" == "teffects" local eqs : coleq e(b)
            local terms ""
            local columns ""
            local j = 0
            foreach term of local cols {
                local ++j
                if "`mode'" == "teffects" {
                    local eq : word `j' of `eqs'
                    if !regexm("`eq'", "^TME[0-9]+$") continue
                }
                if inlist("`term'", "_cons", "o._cons") continue
                local columns "`columns' `term'"
                if regexm("`term'", "(^|#|[0-9]|[bc])o[.]") continue
                * In mlogit's reference equation, stand-alone base
                * indicators survive even when other terms are omitted.
                * They must not move a factor ahead of earlier covariates.
                if regexm("`term'", "^[0-9]+b[.]") & !strpos("`term'", "#") continue
                local terms "`terms' `term'"
            }
            local terms : list uniq terms
            local columns : list uniq columns
            local recover = regexm("`out'", "[*?-]") | strpos(" `out' ", " _all ")
            if !`recover' & "`columns'" != "" {
                * Keep the original factor specification when it resolves to
                * the variables in e(b). A covariate the model omitted for
                * collinearity is there as an o. term: the user asked for it,
                * so it stays. Test both name sets because an abbreviated name
                * may now resolve to an unrelated column.
                quietly fvrevar `columns', list
                local inmodel "`r(varlist)'"
                capture quietly fvrevar `out', list
                if _rc local recover = 1
                else {
                    local typed "`r(varlist)'"
                    local recover = !(`: list inmodel === typed')
                }
            }
            if `recover' {
                local fitted ""
                if "`terms'" != "" {
                    quietly fvrevar `terms', list
                    local fitted "`r(varlist)'"
                }
                local out ""
                foreach term of local columns {
                    if regexm("`term'", "^[0-9]+b[.]") & !strpos("`term'", "#") continue
                    if regexm("`term'", "(^|#|[0-9]|[bc])o[.]") {
                        * Drop the omitted marker. Keep the term if another
                        * equation fitted it, or if the model omitted one of
                        * its variables altogether (as above).
                        quietly fvrevar `term', list
                        local unfitted "`r(varlist)'"
                        local unfitted : list unfitted - fitted
                        local parts : subinstr local term "#" " ", all
                        local plain ""
                        foreach part of local parts {
                            * One group holds level and base marker together:
                            * regexs() of an optional group that matched
                            * nothing prints an error line, even quietly.
                            if regexm("`part'", "^([0-9]*(bn|b|c)?)o[.](.+)$") {
                                local level = regexs(1)
                                local part = regexs(3)
                                if "`level'" == "" & strpos("`term'", "#") local level "c"
                                if "`level'" != "" local part "`level'.`part'"
                            }
                            local plain "`plain'#`part'"
                        }
                        local plain = substr("`plain'", 2, .)
                        local refit : list plain in terms
                        if !`refit' & ("`unfitted'" == "" | ///
                                regexm("`plain'", "[0-9]b[.]")) continue
                        local term "`plain'"
                    }
                    * Without its base, a factor's lowest listed level is read
                    * as the base and silently left unassessed.
                    if regexm("`term'", "^[0-9]+[.](.+)$") & !strpos("`term'", "#") {
                        local factor = regexs(1)
                        foreach column of local columns {
                            if regexm("`column'", "^[0-9]+b[.]`factor'$") {
                                local out "`out' `column'"
                            }
                        }
                    }
                    local out "`out' `term'"
                }
                local out : list uniq out
                if "`out'" == "" {
                    display as error "cannot identify the fitted treatment-model terms"
                    display as error "  specify covariates() explicitly"
                    exit 198
                }
            }
        }
        c_local _psd_rhs = strtrim(`"`out'"')
    }
    local rc = _rc
    set varabbrev `_vao'
    if `rc' == 0 return clear
    if `rc' exit `rc'
end

* File-private helper: reference() on a treatment coded 0/1. Every binary
* formula in psdash fixes level 0 as the reference (control) arm, so only
* reference(0) can be honoured; anything else is refused rather than ignored.
capture program drop _psdash_detect_ref01
program define _psdash_detect_ref01
    version 16.0
    * Take the whole argument, not its first word: reference(0 junk) must
    * not pass as reference(0).
    local reference = strtrim(`"`0'"')
    if `: word count `reference'' > 1 {
        display as error "reference(`reference') takes one treatment level"
        exit 198
    }
    if inlist("`reference'", "", "0") exit
    if "`reference'" != "1" {
        display as error "reference(`reference') is not a treatment level"
        display as error "  treatment levels: 0 1"
        exit 198
    }
    display as error "reference(1) is not supported for a treatment coded 0/1"
    display as error "  binary 0/1 diagnostics use level 0 as the reference (control) arm."
    display as error "  To make level 1 the reference, recode the treatment, e.g."
    display as error "  {cmd:gen byte t = 1 - arm}, and use P(t=1|X) = 1 - ps."
    exit 198
end

* File-private helper (D5): the fit's sampling weight on the logit/probit/
* mlogit routes, where the PS is user-supplied. With a weight requested
* (getwvar/consumewvar) and no wvar(), a pweight/iweight is folded into the
* auto-generated IPW weight. An fweight is a row count, not a multiplier (the
* Ns and ESS would count rows, not expanded observations), so it is refused
* (r(198)) exactly as on the teffects route. Returns the bare weight
* expression in the caller's _psd_fitwexp local (empty when nothing is folded).
capture program drop _psdash_detect_fitwt
program define _psdash_detect_fitwt
    version 16.0
    syntax , CMD(string) [WTYPE(string) WEXP(string) BUILD(integer 0)]
    c_local _psd_fitwexp ""
    if "`wtype'" == "" | !`build' exit
    local _wexp = strtrim(subinstr(`"`wexp'"', "=", "", 1))
    if !inlist("`wtype'", "pweight", "iweight") {
        display as error "`cmd' was fitted with [`wtype'=`_wexp']"
        display as error "  psdash cannot fold a `wtype' into its auto-generated weights;"
        display as error "  expand the data, or name the treatment and PS and supply the"
        display as error "  analysis weight: e.g. {cmd:psdash weights <treatment> <ps>, wvar(<w>)}"
        exit 198
    }
    c_local _psd_fitwexp "`_wexp'"
end

* File-private helper (D5): auto-generated binary 0/1 IPW weight from a
* user-supplied P(A=1|X), multiplied by the fit's sampling weight. Same
* formulas and PS=0/1 guards as the teffects route. Returns the weight name in
* the caller's _bin_wt_storage local.
capture program drop _psdash_detect_binwt
program define _psdash_detect_binwt
    version 16.0
    syntax , TREATment(varname numeric) PS(varname numeric) ///
        ESTImand(string) WEXP(string) [WOUT(name) SAMPLEvar(varname)]

    local wt_storage "_psdash_wt"
    local wt_fixed = 1
    if "`wout'" != "" {
        local wt_storage "`wout'"
        local wt_fixed = 0
    }
    capture confirm variable `wt_storage'
    if _rc == 0 {
        if `wt_fixed' {
            local _wt_auto : char `wt_storage'[_psdash_auto]
            if "`_wt_auto'" != "1" {
                display as error "variable `wt_storage' already exists"
                display as error "  drop or rename it before using psdash"
                exit 110
            }
        }
        drop `wt_storage'
    }
    quietly {
        local _sv ""
        if "`samplevar'" != "" local _sv "& `samplevar'"
        gen double `wt_storage' = .
        if "`estimand'" == "ate" {
            replace `wt_storage' = 1 / `ps' ///
                if `treatment' == 1 & `ps' > 0 `_sv'
            replace `wt_storage' = 1 / (1 - `ps') ///
                if `treatment' == 0 & `ps' < 1 `_sv'
        }
        else if "`estimand'" == "att" {
            replace `wt_storage' = 1 if `treatment' == 1 `_sv'
            replace `wt_storage' = `ps' / (1 - `ps') ///
                if `treatment' == 0 & `ps' < 1 `_sv'
        }
        else if "`estimand'" == "atc" {
            replace `wt_storage' = (1 - `ps') / `ps' ///
                if `treatment' == 1 & `ps' > 0 `_sv'
            replace `wt_storage' = 1 if `treatment' == 0 `_sv'
        }
        replace `wt_storage' = `wt_storage' * (`wexp')
    }
    if `wt_fixed' {
        char `wt_storage'[_psdash_auto] 1
    }
    c_local _bin_wt_storage "`wt_storage'"
end
