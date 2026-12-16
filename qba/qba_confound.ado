*! qba_confound Version 1.2.3  2026/12/16
*! Unmeasured confounding bias analysis
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass
* stata-dev-ignore-file: hardcoded-tempname — every fixed _name is created in the Monte Carlo scratch dataset after preserve + clear, so no caller variable exists to collide with, and restore discards them

/*
Corrects an observed ratio measure of association (OR, RR, HR, IRR) for a
single binary unmeasured confounder using the Schneeweiss (2006) or
Greenland (1996) approach. Optionally computes E-values.

For ratio measures: corrected = observed / bias_factor
For linear coefficients (from_model with linear models):
  corrected = observed - (p1 - p0) * confounder_effect

Simple mode: fixed confounding parameters.

Probabilistic mode (reps()): Monte Carlo draws from distributions.
Percentiles of the resulting bias-adjusted measures form a SYSTEMATIC-ERROR
simulation interval (Fox, MacLehose & Lash 2023): they propagate uncertainty
in the confounding parameters only, and are not corrected confidence
intervals. No total-error arm is offered: the authors' confounding pipeline
builds it from a Mantel-Haenszel stratified table, which this bias-factor
correction does not construct.

E-values follow VanderWeele & Ding (2017). Their Table 1 formula takes a
RISK ratio. Table 2 gives the conversions for other measures, and
commonoutcome selects them:
  measure(OR), outcome >15%  ->  RR ~ sqrt(OR)
  measure(HR), outcome >15%  ->  RR ~ (1-0.5^sqrt(HR)) / (1-0.5^sqrt(1/HR))
  measure(RR) / measure(IRR) ->  inserted directly at any prevalence
Without commonoutcome an OR or HR is inserted directly, which Table 2
permits only for a rare (<15%) outcome.

References:
  Fox MP, MacLehose RF, Lash TL. Applying Quantitative Bias Analysis to
    Epidemiologic Data. 2nd ed. Springer; 2021. Chapter 5.
  Schneeweiss S. Sensitivity analysis and external adjustment for
    unmeasured confounders. Pharmacoepidemiol Drug Saf. 2006;15:291-303.
  VanderWeele TJ, Ding P. Sensitivity Analysis in Observational
    Research: Introducing the E-Value. Ann Intern Med. 2017;167:268-274.
    (Table 1 risk-ratio formula; Table 2 measure conversions; Table 3
    contextual interpretation)
  Fox MP, MacLehose RF, Lash TL. SAS and R code for probabilistic
    quantitative bias analysis for misclassified binary variables and
    binary unmeasured confounders. Int J Epidemiol. 2023;52(5):1624-1633.
    (systematic- vs total-error simulation intervals)
*/

capture program drop qba_confound
program define qba_confound, rclass
    version 16.0
    local _saved_varabbrev = c(varabbrev)
    set varabbrev off
    local restore_rng = 0
    local restore_data = 0
    capture noisily {

        * Validate the complete original grammar before reparsing raw bytes.
        * Scientific-notation locals from this first parse are discarded.
        local _raw_numeric_syntax : copy local 0
    syntax , [ESTimate(real -999) ///
	        MEAsure(string) ///
	        P1(real -1) P0(real -1) ///
	        RRcd(real -1) RRud(real -1) CONFeffect(real -999) ///
	        Reps(integer 0) ///
	        dist_p1(string) dist_p0(string) dist_rr(string) ///
	        dist_confeffect(string) ///
	        Seed(integer -1) Level(cilevel) ///
	        EVAlue CI_bound(real -999) COMmonoutcome ///
	        from_model COEF(string) ///
	        SAving(string asis)]
        local 0 : copy local _raw_numeric_syntax
    syntax , [ESTimate(string asis) ///
	        MEAsure(string) ///
	        P1(string asis) P0(string asis) ///
	        RRcd(string asis) RRud(string asis) CONFeffect(string asis) ///
	        Reps(integer 0) ///
	        dist_p1(string) dist_p0(string) dist_rr(string) ///
	        dist_confeffect(string) ///
	        Seed(string) Level(cilevel) ///
	        EVAlue CI_bound(string asis) COMmonoutcome ///
	        from_model COEF(string) ///
	        SAving(string asis)]

        * Record which options the caller supplied BEFORE filling defaults.
        * Presence decides every branch below; no value is reserved as an
        * "omitted" sentinel, so any in-domain explicit value is accepted and
        * every out-of-domain one meets its own domain check.
        foreach _numopt in estimate p1 p0 rrcd rrud confeffect ci_bound seed {
            local has_`_numopt' = (`"`macval(`_numopt')'"' != "")
        }
        * Keep raw continuous values after native type validation.
        foreach _numopt in estimate p1 p0 rrcd rrud confeffect ci_bound {
            if !`has_`_numopt'' local `_numopt' .
            _qba_number `_numopt' ``_numopt''
        }
        * seed() was validated as an integer by the first parse; set seed
        * accepts 0 to 2^31-1 and silently folds a negative seed onto its
        * absolute value, so seed(-2) and seed(2) would give the same draws.
        if `has_seed' {
            local seed = `seed'
            if missing(`seed') | `seed' < 0 | `seed' > 2147483647 {
                display as error "seed() must be an integer between 0 and 2147483647"
                exit 198
            }
        }

	    if `reps' < 0 {
	        display as error "reps() must be a nonnegative integer"
	        exit 198
	    }
	    if `has_ci_bound' & "`evalue'" == "" {
	        display as error "ci_bound() requires evalue"
	        exit 198
	    }
	    if "`commonoutcome'" != "" & "`evalue'" == "" {
	        display as error "commonoutcome requires evalue"
	        exit 198
	    }
	    if `reps' == 0 {
	        if `"`macval(saving)'"' != "" {
	            display as error "saving() requires reps()"
	            exit 198
	        }
	        if `"`dist_p1'"' != "" | `"`dist_p0'"' != "" | ///
	            `"`dist_rr'"' != "" | `"`dist_confeffect'"' != "" {
	            display as error "dist_*() options require reps()"
	            exit 198
	        }
	        if `has_seed' {
	            display as error "seed() requires reps()"
	            exit 198
	        }
	    }

    local savefile ""
    local save_replace ""
    if `"`macval(saving)'"' != "" {
        _qba_parse_saving, saving(`macval(saving)')
        local savefile = r(filename)
        local save_replace "`r(replace)'"
    }

    * Get estimate from model, active estimator contract, or option
    local is_linear = 0
    local se_treat .
    local contract_flag = 0
    local contract_source ""
    local contract_cmd ""
    local contract_outcome ""
    local contract_treatment ""
    local contract_estimand ""
    local model_measure ""
    if "`from_model'" != "" {
        if `has_estimate' {
            display as error "cannot specify both estimate() and from_model"
            exit 198
        }
        * Check for estimation results
        capture confirm matrix e(b)
        if _rc {
            display as error "no estimation results found; run a model first"
            exit 301
        }
        * glm, irls reports a failed fit only through e(rc).
        if e(converged) == 0 | (!missing(e(rc)) & e(rc) != 0) {
            display as error "the active model did not converge"
            exit 430
        }
        if `has_ci_bound' {
            display as error "ci_bound() cannot be combined with from_model"
            exit 198
        }
        * Get treatment variable: eligible coefficients are the main-equation
        * terms only. Ancillary parameters (streg /ln_p, /lnsigma, /lngamma;
        * nbreg /lnalpha; melogit variance components; etc.) sit in a separate
        * equation (coleq "/") and must never be treated as the treatment.
        local names : colnames e(b)
        local eqs   : coleq e(b)
        local main_eq : word 1 of `eqs'
        if "`e(cmd2)'" == "stcox" & "`main_eq'" == "tvc" {
            display as error "the active stcox model has only time-varying coefficients"
            exit 198
        }
        local ncols  : word count `names'
        local n_coefs = 0
        local first_coef ""
        local eligible_names ""
        forvalues i = 1/`ncols' {
            local v  : word `i' of `names'
            local eq : word `i' of `eqs'
            local _is_omitted = (strpos("`v'", "b.") > 0 | strpos("`v'", "o.") > 0)
            if "`v'" != "_cons" & !`_is_omitted' & "`eq'" == "`main_eq'" {
                local ++n_coefs
                if "`first_coef'" == "" local first_coef "`v'"
                local eligible_names "`eligible_names' `v'"
            }
        }
        if `n_coefs' == 0 {
            display as error "no treatment variable found in estimation results"
            exit 198
        }
        if "`coef'" != "" {
            * coef() must name an eligible main-equation coefficient
            local found = 0
            foreach v of local eligible_names {
                if "`v'" == "`coef'" {
                    local found = 1
                    continue, break
                }
            }
            if !`found' {
                * Distinguish "not in the model" from "ineligible column"
                * (constant, base, omitted, or ancillary parameter)
                local in_model = 0
                foreach v of local names {
                    if "`v'" == "`coef'" local in_model = 1
                }
                if `in_model' {
                    display as error ///
                        "coef(`coef') is a constant, base, omitted, or ancillary coefficient"
                }
                else {
                    display as error "coef(`coef') not found in estimation results"
                }
                exit 198
            }
            local treat_var "`coef'"
        }
        else if `n_coefs' == 1 {
            local treat_var "`first_coef'"
        }
        else {
            display as error "multiple coefficients found; specify coef(coefname)"
            display as error "available: `eligible_names'"
            exit 198
        }
        _qba_number b_treat _b[`treat_var']
        _qba_number se_treat _se[`treat_var']
        * Exponentiate only for log-scale models (logistic, Cox, Poisson, etc.)
        * For the st-family, e(cmd) holds the distribution ("cox", "weibull",
        * "lnormal", ...) while e(cmd2) holds the st-command ("stcox"/"streg");
        * key survival detection off e(cmd2). stcrreg instead reports itself
        * in e(cmd), and its exponentiated coefficient is a subhazard ratio.
        local ecmd "`e(cmd)'"
        local ecmd2 "`e(cmd2)'"
        * The mixed and population-averaged wrappers identify the fitted
        * command in e(cmd2). A generic meglm or xtgee can use another link.
        if ("`ecmd'" == "meglm" & inlist("`ecmd2'", "melogit", "mepoisson")) | ///
            ("`ecmd'" == "xtgee" & inlist("`ecmd2'", "xtlogit", "xtpoisson", "xtnbreg")) {
            local ecmd "`ecmd2'"
        }
        local st_cmd ""
        if inlist("`ecmd2'", "stcox", "streg") local st_cmd "`ecmd2'"
        if inlist("`st_cmd'", "stcox", "streg") {
            * Compare the predictors in each fitted term, including factor
            * variables and interactions (e.g. 2.drug versus tvc(drug)).
            local varying_predictors ""
            forvalues i = 1/`ncols' {
                local eq : word `i' of `eqs'
                local v : word `i' of `names'
                if inlist("`eq'", "`main_eq'", "/") | "`v'" == "_cons" continue
                if strpos("`v'", "b.") | strpos("`v'", "o.") continue
                local parts : subinstr local v "#" " ", all
                foreach part of local parts {
                    local predictor = regexr("`part'", "^.*[.]", "")
                    local varying_predictors `varying_predictors' `predictor'
                }
            }
            local parts : subinstr local treat_var "#" " ", all
            foreach part of local parts {
                local predictor = regexr("`part'", "^.*[.]", "")
                if `: list predictor in varying_predictors' {
                    display as error "the effect of `predictor' varies with time in the active `st_cmd' model"
                    display as error "a single hazard ratio cannot be derived from coef(`treat_var')"
                    exit 198
                }
            }
        }
        if "`ecmd'" == "cloglog" {
            display as error ///
                "cloglog coefficients are cumulative-hazard ratios, not risk ratios"
            display as error ///
                "from_model cannot derive a single RR; use estimate() with an independently calculated risk ratio"
            exit 198
        }
        if "`ecmd'" == "stcrreg" {
            display as error ///
                "stcrreg reports a subhazard ratio, which qba_confound does not support"
            display as error ///
                "do not relabel a subhazard ratio as RR or HR"
            exit 198
        }
        * streg accelerated-failure-time distributions (lognormal, loglogistic,
        * gamma) report a time ratio, not a hazard ratio (e(frm2)=="time"). The
        * confounding bias factor corrects a risk/rate/hazard ratio; a time ratio
        * is a different scale and cannot be corrected here.
        if "`st_cmd'" == "streg" & "`e(frm2)'" == "time" {
            display as error ///
                "streg accelerated-failure-time models report a time ratio, not a hazard ratio"
            display as error ///
                "qba_confound corrects ratio measures (OR/RR/HR); refit with a proportional-hazards distribution (e.g. dist(weibull), dist(exponential))"
            exit 198
        }
        if inlist("`ecmd'", "stcox", "streg") | ///
            inlist("`st_cmd'", "stcox", "streg") {
            if "`measure'" != "" & strupper("`measure'") != "HR" {
                local hr_cmd "`st_cmd'"
                if "`hr_cmd'" == "" local hr_cmd "`ecmd'"
                display as error ///
                    "`hr_cmd' from_model reports a hazard ratio; specify measure(HR) or omit measure()"
                exit 198
            }
        }
        local is_logscale = 0
        local is_linearscale = inlist("`ecmd'", "regress", "areg", "cnsreg")
        if inlist("`ecmd'", "logistic", "logit", "stcox", "poisson", "nbreg") {
            local is_logscale = 1
        }
        if inlist("`ecmd'", "clogit", "xtlogit", "xtpoisson", "xtnbreg", "melogit", "mepoisson") {
            local is_logscale = 1
        }
        if "`ecmd'" == "streg" {
            local is_logscale = 1
        }
        * st-family via e(cmd2): stcox is hazard-scale, and any streg reaching
        * here is a proportional-hazards parameterization.
        if inlist("`st_cmd'", "stcox", "streg") {
            local is_logscale = 1
        }
        if "`ecmd'" == "glm" {
            local elink = strlower("`e(link)'")
            if inlist("`elink'", "log", "logit", "glim_l02", "glim_l03") {
                local is_logscale = 1
            }
            else if inlist("`elink'", "identity", "glim_l01") {
                local is_linearscale = 1
            }
        }
        * Critical value: the model's own r(table) uses Student's t with
        * e(df_r) degrees of freedom whenever the estimator posts a positive
        * e(df_r) (regress, areg, cnsreg, svy, ...), and the normal otherwise.
        * Reuse the same rule so the reported interval is the model's interval.
        * In a saturated regression _se[] can return zero although the
        * model reports no SE or confidence limits for the coefficient.
        if e(df_r) == 0 local se_treat .
        if !missing(e(df_r)) & e(df_r) > 0 {
            local ci_crit : display "(" regexr(string(invttail(e(df_r), (100-`level')/200), "%21x"), "^[+]", "") ")"
        }
        else {
            local ci_crit : display "(" regexr(string(invnormal((100+`level')/200), "%21x"), "^[+]", "") ")"
        }
        if `is_logscale' {
            _qba_number estimate exp(`b_treat')
            _qba_number est_lo exp(`b_treat' - `ci_crit' * `se_treat')
            _qba_number est_hi exp(`b_treat' + `ci_crit' * `se_treat')
        }
        else if `is_linearscale' {
            * Linear model: use coefficient directly
            local estimate `b_treat'
            _qba_number est_lo `b_treat' - `ci_crit' * `se_treat'
            _qba_number est_hi `b_treat' + `ci_crit' * `se_treat'
            local is_linear = 1
        }
        else {
            display as error ///
                "`ecmd' does not report a supported ratio- or additive-scale coefficient"
            display as error ///
                "use estimate() with a supported ratio measure, or refit a supported model"
            exit 198
        }
        local from_model_flag = 1

        * Measure reported by the model, used unless the caller labels it
        if inlist("`ecmd'", "logistic", "logit", "clogit", "xtlogit", "melogit") {
            local model_measure "OR"
        }
        else if inlist("`ecmd'", "stcox", "streg") {
            local model_measure "HR"
        }
        else if "`ecmd'" == "poisson" {
            local model_measure "RR"
        }
        else if inlist("`ecmd'", "nbreg", "xtpoisson", "xtnbreg", "mepoisson") {
            local model_measure "RR"
        }
        else if "`ecmd'" == "glm" {
            local elink2 = strlower("`e(link)'")
            if inlist("`elink2'", "logit", "glim_l02") local model_measure "OR"
            else if inlist("`elink2'", "log", "glim_l03") local model_measure "RR"
        }
        * st-family PH coefficients are hazard ratios.
        if "`model_measure'" == "" & inlist("`st_cmd'", "stcox", "streg") {
            local model_measure "HR"
        }
        if "`measure'" == "" local measure "`model_measure'"
    }
    else {
        if !`has_estimate' {
            _qba_detect_contract
            if r(has_contract) {
                _qba_number estimate r(estimate)
                _qba_number est_lo r(ci_lo)
                _qba_number est_hi r(ci_hi)
                _qba_number se_treat r(se)
                local contract_flag = 1
                local contract_source "`r(source)'"
                local contract_cmd "`r(cmd)'"
                local contract_outcome "`r(outcome)'"
                local contract_treatment "`r(treatment)'"
                local contract_estimand "`r(estimand)'"
                local contract_measure "`r(measure)'"
                local ecmd "`contract_cmd'"
                local from_model_flag = 0
                if "`contract_measure'" == "OR" | "`contract_measure'" == "RR" {
                    if "`measure'" != "" & strupper("`measure'") != "`contract_measure'" {
                        display as error "measure() conflicts with the active `contract_source' contract (`contract_measure')"
                        exit 198
                    }
                    local measure "`contract_measure'"
                }
                else {
                    local is_linear = 1
                }
            }
            else {
                display as error "must specify estimate() or from_model"
                exit 198
            }
        }
        else {
	            if missing(`estimate') | `estimate' <= 0 {
	                display as error "estimate() must be > 0"
	                exit 198
	            }
            local from_model_flag = 0
        }
    }

    * Reject coef() without from_model
    if "`coef'" != "" & "`from_model'" == "" {
        display as error "coef() requires from_model"
        exit 198
    }

    * Defaults
    if `is_linear' {
        * A linear coefficient is a difference, not a ratio: a ratio label
        * would be silently overwritten, so refuse it instead.
        if "`measure'" != "" & strlower("`measure'") != "coefficient" {
            display as error ///
                "`ecmd' reports a linear coefficient; specify measure(coefficient) or omit measure()"
            exit 198
        }
        local measure "coefficient"
    }
    else {
        if "`measure'" == "" local measure "RR"
        local measure = strupper("`measure'")
        * HR and IRR are corrected identically to RR by the bias factor; they
        * are accepted as distinct labels because the E-value conversion in
        * VanderWeele & Ding Table 2 differs by measure.
        if !inlist("`measure'", "OR", "RR", "HR", "IRR") {
            display as error "measure() must be OR, RR, HR, or IRR"
            exit 198
        }
        * The label selects the E-value conversion. An odds ratio may stand in
        * for a hazard ratio (pooled logistic), and a log-link model may
        * report risks or rates; any other relabeling contradicts the scale.
        if ("`model_measure'" == "OR" & !inlist("`measure'", "OR", "HR")) | ///
            ("`model_measure'" == "RR" & !inlist("`measure'", "RR", "IRR")) {
            local model_scale "an odds ratio (OR)"
            if "`model_measure'" == "RR" local model_scale "a risk or rate ratio (RR or IRR)"
            display as text "{bf:Note:} measure(`measure') contradicts the active `ecmd' model,"
            display as text "  which reports `model_scale'. The estimate is unchanged,"
            display as text "  but the label selects the E-value conversion."
        }
    }
    if !`is_linear' & (missing(`estimate') | `estimate' <= 0) {
        display as error "ratio-measure estimates must be > 0"
        exit 198
    }
    local has_est_ci = 0
    local ci_label "`level'% CI"
    if `from_model_flag' {
        local has_est_ci = !missing(`est_lo', `est_hi')
        if !`is_linear' & `est_lo' <= 0 local has_est_ci = 0
        if !`has_est_ci' {
            display as text "{bf:Note:} a confidence interval is unavailable for the selected coefficient."
        }
    }
    else if `contract_flag' {
        * The source supplied the interval. level() only controls new
        * calculations and cannot change the coverage of those limits.
        local ci_label "CI"
        if e(level) > 0 & e(level) < 100 local ci_label "`=e(level)'% CI"
        if `est_lo' < . & `est_hi' < . local has_est_ci = 1
        if `has_est_ci' & `est_lo' > `est_hi' {
            local has_est_ci = 0
            display as text "{bf:Note:} the active `contract_source' confidence limits are reversed."
            display as text "  The contract CI is not used."
        }
        * A ratio measure lives on (0, inf); a contract interval with a
        * nonpositive limit is on another scale. It is treated as unavailable:
        * the correction and the point E-value still run, but no CI is
        * reported and no E-value is computed from that bound.
        if !`is_linear' & (`est_lo' <= 0 | `est_hi' <= 0) {
            local has_est_ci = 0
            display as text "{bf:Note:} the active `contract_source' contract reports a nonpositive"
            display as text "  confidence limit for measure `measure' (e(ci_lo), e(ci_hi)); a ratio"
            display as text "  interval must lie in (0, inf), so the contract CI is not used."
        }
    }

	    * Need confounding parameters for correction (not for E-value only)
	    local do_correction = 0
	    if `is_linear' {
	        if `has_rrcd' | `has_rrud' | `"`dist_rr'"' != "" {
	            display as error "linear from_model corrections require confeffect(), not rrcd()/rrud()"
	            exit 198
	        }
	        if `has_confeffect' | `"`dist_confeffect'"' != "" | ///
	            `has_p1' | `has_p0' {
	            if !`has_p1' | !`has_p0' | !`has_confeffect' {
	                display as error "linear confounding requires p1(), p0(), and confeffect()"
	                exit 198
	            }
	            local do_correction = 1
	        }
	    }
	    else {
	        if `has_confeffect' | `"`dist_confeffect'"' != "" {
	            display as error "confeffect() is only supported with linear from_model"
	            exit 198
	        }
	        if `has_p1' & `has_p0' & (`has_rrcd' | `has_rrud') {
	            local do_correction = 1
	        }
	        else if `has_p1' | `has_p0' | `has_rrcd' | `has_rrud' {
	            display as error "confounding correction requires p1(), p0(), and rrcd() or rrud()"
	            exit 198
	        }
	    }
	    if `do_correction' == 0 & "`evalue'" == "" {
	        display as error "specify confounding parameters or evalue"
	        exit 198
	    }

    * Validate confounding parameters
    if `do_correction' {
	        if missing(`p1') | `p1' < 0 | `p1' > 1 {
	            display as error "p1() must be in [0, 1]"
	            exit 198
	        }
	        if missing(`p0') | `p0' < 0 | `p0' > 1 {
	            display as error "p0() must be in [0, 1]"
	            exit 198
	        }
	        if `has_rrcd' & (missing(`rrcd') | `rrcd' <= 0) {
	            display as error "rrcd() must be > 0"
	            exit 198
	        }
	        if `has_rrud' & (missing(`rrud') | `rrud' <= 0) {
	            display as error "rrud() must be > 0"
	            exit 198
	        }
        * Reject specifying both rrcd and rrud
	        if !`is_linear' & `has_rrcd' & `has_rrud' {
	            display as error "specify rrcd() or rrud(), not both"
	            exit 198
	        }
	        if `is_linear' {
	            if missing(`confeffect') {
	                display as error "confeffect() must be nonmissing"
	                exit 198
	            }
	        }
	        else {
	            if `has_rrud' {
	                local use_rrud = 1
	                local rr_val `rrud'
	            }
	            else {
	                local use_rrud = 0
	                local rr_val `rrcd'
	            }
	        }
	    }

	    * E-VALUE
    if "`evalue'" != "" {
        if `is_linear' {
            display as text ""
            display as text "{bf:Note:} E-value requires a ratio measure (OR, RR, HR, or IRR)."
            display as text "The estimate from `ecmd' is a linear coefficient."
            display as text "E-value computation is skipped for linear models."
            display as text ""
            local evalue ""
        }
        else {
            * VanderWeele & Ding (2017) Table 1 takes a RISK ratio. Table 2
            * fixes the conversion for the other ratio measures: for a common
            * outcome an OR enters as sqrt(OR) and an HR through the
            * (1-0.5^sqrt(HR))/(1-0.5^sqrt(1/HR)) approximation; a rate ratio
            * enters directly. Without commonoutcome the estimate is inserted
            * directly, which Table 2 licenses only for a rare (<15%) outcome.
            local eval_conv "none"
            if "`commonoutcome'" != "" {
                if "`measure'" == "OR" {
                    local eval_conv "sqrtor"
                }
                else if "`measure'" == "HR" {
                    local eval_conv "hrcommon"
                }
            }
            * Select the bound on the original scale. Both conversions
            * are monotone and map 1 to 1.
            local ci_use .
            if `has_ci_bound' {
                if missing(`ci_bound') | `ci_bound' <= 0 {
                    display as error "ci_bound() must be > 0"
                    exit 198
                }
                local ci_use `ci_bound'
            }
            else if `from_model_flag' & !missing(`se_treat') {
                * Even when the far limit overflows on exponentiation, the
                * near limit and whether the log interval crosses zero are known.
                if abs(`b_treat') <= `ci_crit' * `se_treat' local ci_use 1
                else if `estimate' >= 1 local ci_use `est_lo'
                else local ci_use `est_hi'
            }
            else if `has_est_ci' {
                if `estimate' >= 1 local ci_use `est_lo'
                else local ci_use `est_hi'
            }

            tempname eval_point eval_ci rr_for_eval rr_eval
            scalar `eval_ci' = .
            foreach target in point ci {
                local x `estimate'
                if "`target'" == "ci" {
                    if missing(`ci_use') continue
                    if (`estimate' >= 1 & `ci_use' <= 1) | ///
                        (`estimate' < 1 & `ci_use' >= 1) {
                        scalar `eval_ci' = 1
                        continue
                    }
                    local x `ci_use'
                }
                scalar `rr_eval' = `x'
                if "`eval_conv'" == "sqrtor" {
                    scalar `rr_eval' = sqrt(`x')
                }
                else if "`eval_conv'" == "hrcommon" {
                    * expm1 retains small 1 - 0.5^z terms in Table 2.
                    scalar `rr_eval' = expm1(-ln(2) * sqrt(`x')) / ///
                        expm1(-ln(2) / sqrt(`x'))
                }
                if "`target'" == "point" scalar `rr_for_eval' = `rr_eval'
                if `rr_eval' < 1 scalar `rr_eval' = 1 / `rr_eval'
                * Factor out RR so the square root never needs RR squared.
                scalar `eval_`target'' = `rr_eval' * (1 + sqrt((`rr_eval' - 1) / `rr_eval'))
                if missing(`eval_`target'') {
                    display as error "E-value is outside the numeric range"
                    exit 198
                }
            }
        }
    }

    * Label for display: linear models show "Coefficient" instead of OR/RR
    if `is_linear' {
        local meas_label "Coefficient"
    }
    else {
        local meas_label "`measure'"
    }

	    * SIMPLE BIAS ANALYSIS
    if `reps' == 0 {
        if `do_correction' {
	            if `is_linear' {
	                * Subtractive correction for linear coefficients
	                * MD_adj = MD_obs - (p1 - p0) * confounder_effect
	                _qba_number corrected `estimate' - (`p1' - `p0') * `confeffect'
            }
            else {
                * Schneeweiss (1a) for both aliases. A weighted sum avoids
                * losing small positive RRs when prevalence is near one.
                tempname bf corrected ratio
                scalar `bf' = (`p1' * `rr_val' + (1 - `p1')) / ///
                    (`p0' * `rr_val' + (1 - `p0'))
                scalar `corrected' = `estimate' / `bf'
                scalar `ratio' = 1 / `bf'
                if missing(`bf', `corrected', `ratio') | min(`bf', `corrected', `ratio') <= 0 {
                    display as error "confounding correction is outside the numeric range"
                    exit 198
                }
            }
        }

        * Display
        display as text ""
        display as text "{bf:Quantitative Bias Analysis: Unmeasured Confounding}"
        display as text ""
        display as text "  Observed `meas_label': " as result %9.4f `estimate'

        if `has_est_ci' {
            display as text "  `ci_label':     " as result %9.4f `est_lo' ///
                as text " - " as result %9.4f `est_hi'
            if `from_model_flag' {
                display as text "  (from last estimation command)"
            }
            else {
                display as text "  (from active `contract_source' contract)"
                if "`contract_estimand'" != "" {
                    display as text "  Estimand:     " as result "`contract_estimand'"
                }
            }
        }
        display as text ""

        if `do_correction' {
            display as text "{bf:Confounding parameters}"
            display as text "  P(U=1 | E=1): " as result %6.4f `p1'
            display as text "  P(U=1 | E=0): " as result %6.4f `p0'
	            if `is_linear' {
	                display as text "  Confounder effect: " as result %9.4f `confeffect'
	            }
	            else if `use_rrud' {
	                display as text "  RR(U->D):     " as result %6.4f `rrud'
	            }
            else {
                display as text "  RR(C->D):     " as result %6.4f `rrcd'
            }
            display as text ""
            display as text "{bf:Results}"
	            if `is_linear' {
	                display as text "  Correction:  " as result %9.4f ///
	                    -(`p1' - `p0') * `confeffect'
	                display as text "  Corrected `meas_label':  " as result %9.4f `corrected'
            }
            else {
                display as text "  Bias factor:     " as result %9.4f `bf'
                display as text "  Corrected `meas_label':  " as result %9.4f `corrected'
                display as text "  Ratio (corrected/observed): " as result %6.4f `ratio'
                if inlist("`measure'", "OR", "HR") {
                    display as text "  With cohort risk inputs, the RR bias factor gives an approximate `measure'."
                }
            }
        }

        if "`evalue'" != "" {
            display as text ""
            display as text "{bf:E-value (VanderWeele & Ding 2017)}"
            _qba_evalue_scale, measure(`measure') conv(`eval_conv') ///
                rrused(`rr_for_eval') common(`commonoutcome')
            display as text "  E-value (point):  " as result %9.4f `eval_point'
            if `eval_ci' < . {
                display as text "  E-value (CI):     " as result %9.4f `eval_ci'
            }
            display as text ""
            display as text "  Interpret against the confounder-treatment and"
            display as text "  confounder-outcome associations that are plausible here;"
            display as text "  the E-values of the measured covariates are the natural"
            display as text "  comparison (VanderWeele & Ding 2017, Table 3)."
        }

        * Store results
        return scalar observed = `estimate'
        return local measure "`measure'"
        return local method "simple"
        if `is_linear' {
            return local correction_type "subtractive"
        }
        if `do_correction' {
            return scalar corrected = `corrected'
            if !`is_linear' {
                return scalar bias_factor = `bf'
            }
            return scalar p1 = `p1'
            return scalar p0 = `p0'
	            if `is_linear' {
	                return scalar confeffect = `confeffect'
	            }
	            else if `use_rrud' {
	                return scalar rrud = `rrud'
	            }
            else {
                return scalar rrcd = `rrcd'
            }
            if !`is_linear' & "`ratio'" != "" {
                return scalar ratio = `ratio'
            }
        }
        if "`evalue'" != "" {
            return scalar evalue = `eval_point'
            if `eval_ci' < . {
                return scalar evalue_ci = `eval_ci'
            }
            return scalar evalue_rr = `rr_for_eval'
            return local evalue_conv "`eval_conv'"
        }
        if `has_est_ci' {
            return scalar ci_lower = `est_lo'
            return scalar ci_upper = `est_hi'
        }
        if (`from_model_flag' | `contract_flag') & `se_treat' < . {
            return scalar se = `se_treat'
        }
        if `contract_flag' {
            return local source "`contract_source'"
            return local cmd "`contract_cmd'"
            return local outcome "`contract_outcome'"
            return local treatment "`contract_treatment'"
            return local estimand "`contract_estimand'"
        }
    }

	    * PROBABILISTIC BIAS ANALYSIS
    else {
        if !`do_correction' {
            display as error "confounding parameters required for probabilistic analysis"
            exit 198
        }
        if `reps' < 100 {
            display as error "reps() must be at least 100"
            display as error ///
                "100 is a floor, not a stability guarantee; Fox, MacLehose & Lash (2023) use 10^5-10^6 replications"
            exit 198
        }

        if "`dist_p1'" == "" local dist_p1 "constant `p1'"
        if "`dist_p0'" == "" local dist_p0 "constant `p0'"
	        if `is_linear' {
	            if "`dist_confeffect'" == "" local dist_confeffect "constant `confeffect'"
	        }
	        else {
	            if "`dist_rr'" == "" local dist_rr "constant `rr_val'"
	        }

        local saved_rngstate = c(rngstate)
        local restore_rng = 1
        if `has_seed' set seed `seed'
        preserve
        local restore_data = 1
	        quietly {
	            clear
	            set obs `reps'
	            _qba_require_distributions

		            gen byte _draw_invalid = 0
		            _qba_draw_checked, bundled dist(`"`dist_p1'"') gen(_p1) n(`reps') ///
		                invalid(_draw_invalid) lower(0) upper(1)
		            _qba_draw_checked, bundled dist(`"`dist_p0'"') gen(_p0) n(`reps') ///
		                invalid(_draw_invalid) lower(0) upper(1)
		            if `is_linear' {
		                _qba_draw_checked, bundled dist(`"`dist_confeffect'"') gen(_conf_eff) ///
		                    n(`reps') invalid(_draw_invalid)
		            }
		            else {
		                _qba_draw_checked, bundled dist(`"`dist_rr'"') gen(_rr) n(`reps') ///
		                    invalid(_draw_invalid) lower(0) loweropen
		            }
		            count if _draw_invalid == 1
		            local n_draw_invalid = r(N)

	            if `is_linear' {
	                * Subtractive correction for linear coefficients
	                gen double _result = `estimate' - (_p1 - _p0) * _conf_eff
	                replace _result = . if _draw_invalid == 1
	                replace _result = . if _result >= .
            }
            else {
                gen double _result = `estimate'
                _qba_adjust_ratio _result, p1(_p1) p0(_p0) rr(_rr) factor(_bf)
                replace _result = . if _draw_invalid == 1
                replace _result = . if _result <= 0 | _result >= .
            }

            count if _result < .
            local n_valid = r(N)
        }

        if `n_valid' == 0 {
            display as error "all replicates produced invalid results"
            exit 198
        }

        local pct_invalid = round(100 * (`reps' - `n_valid') / `reps', .001)
        if 5 * (`reps' - `n_valid') > `reps' {
            display as text "{bf:Warning:} `pct_invalid'% of replicates produced" ///
                " invalid results."
            if `n_draw_invalid' > 0 {
                display as text "  (`n_draw_invalid' had out-of-support parameter draws)"
            }
            display as text "Consider narrowing the bias parameter distributions."
        }

	        local save_rc = 0
	        quietly {
		            _qba_mc_summary _result, level(`level')
		            tempname mc_mean mc_median mc_sd mc_lo mc_hi
		            scalar `mc_mean' = r(mean)
	            scalar `mc_median' = r(median)
	            scalar `mc_sd' = r(sd)
	            scalar `mc_lo' = r(ci_lower)
	            scalar `mc_hi' = r(ci_upper)

	            if `"`macval(saving)'"' != "" {
	                if `is_linear' {
	                    keep _p1 _p0 _conf_eff _result
	                }
	                else {
	                    keep _p1 _p0 _rr _bf _result
	                    rename _bf bias_factor
                }
	                rename _result corrected_`=strlower("`measure'")'
	                rename _p1 p1
	                rename _p0 p0
	                if `is_linear' {
	                    rename _conf_eff confounder_effect
	                }
	                else {
	                    rename _rr rr_confounder
	                }
	                if "`save_replace'" != "" {
	                    capture noisily save `"`macval(savefile)'"', replace
	                }
	                else {
	                    capture noisily save `"`macval(savefile)'"'
	                }
	                local save_rc = _rc
	            }
	        }
        restore
        local restore_data = 0
        * A failed export still posts a successful analysis and consumes draws.
        local restore_rng = 0

        * Display
        display as text ""
        display as text "{bf:Probabilistic Bias Analysis: Unmeasured Confounding}"
        display as text ""
        display as text "Replications: " as result %8.0fc `reps' ///
            as text "  (valid: " as result %8.0fc `n_valid' as text ")"
        display as text ""
        display as text "  Observed `meas_label':  " as result %9.4f `estimate'
        display as text ""
        display as text "{bf:Corrected `meas_label' (Monte Carlo)}"
        if inlist("`measure'", "OR", "HR") {
            display as text "  With cohort risk inputs, the RR bias factor gives an approximate `measure'."
        }
        display as text "  Median:   " as result %9.4f `mc_median'
        display as text "  Mean:     " as result %9.4f `mc_mean'
        display as text "  SD:       " as result %9.4f `mc_sd'
        display as text "  `level'% simulation interval: " as result %9.4f `mc_lo' ///
            as text " - " as result %9.4f `mc_hi'
        display as text "  (systematic error only: percentiles over bias-parameter draws,"
        display as text "   not a corrected confidence interval)"

        if "`evalue'" != "" {
            display as text ""
            display as text "{bf:E-value (VanderWeele & Ding 2017)}"
            _qba_evalue_scale, measure(`measure') conv(`eval_conv') ///
                rrused(`rr_for_eval') common(`commonoutcome')
            display as text "  E-value (point):  " as result %9.4f `eval_point'
            if `eval_ci' < . {
                display as text "  E-value (CI):     " as result %9.4f `eval_ci'
            }
        }

        * Store results
        return scalar observed = `estimate'
        return scalar corrected = `mc_median'
        return scalar mean = `mc_mean'
        return scalar sd = `mc_sd'
        return scalar ci_lower = `mc_lo'
        return scalar ci_upper = `mc_hi'
        return scalar reps = `reps'
        return scalar n_valid = `n_valid'
        return scalar n_draw_invalid = `n_draw_invalid'
        return local measure "`measure'"
        return local method "probabilistic"
        return local interval "systematic-error simulation interval"
        if (`from_model_flag' | `contract_flag') & `se_treat' < . {
            return scalar se = `se_treat'
        }
        if `contract_flag' {
            return local source "`contract_source'"
            return local cmd "`contract_cmd'"
            return local outcome "`contract_outcome'"
            return local treatment "`contract_treatment'"
            return local estimand "`contract_estimand'"
        }
        if `is_linear' {
            return local correction_type "subtractive"
        }
	        if "`evalue'" != "" {
	            return scalar evalue = `eval_point'
	            if `eval_ci' < . {
	                return scalar evalue_ci = `eval_ci'
	            }
	            return scalar evalue_rr = `rr_for_eval'
	            return local evalue_conv "`eval_conv'"
	        }
	        if `save_rc' {
	            display as error "saving() failed; analytical results are posted in r()"
	            exit `save_rc'
	        }
	    }

    }
    local rc = _rc
    if `restore_data' capture restore
    if `restore_rng' capture set rngstate `saved_rngstate'
    set varabbrev `_saved_varabbrev'
    if `rc' exit `rc'
end
