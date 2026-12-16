*! _psdash_ltmle_diagnostics Version 1.9.6  2026/12/16
*! Longitudinal propensity score diagnostics engine (ltmle, msm, tte sources)
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass

program define _psdash_ltmle_diagnostics, rclass
    version 16.0
    local _vao = c(varabbrev)
    set varabbrev off
    capture noisily {

        syntax , TREATment(varname numeric) PERiod(varname numeric) ///
            PSVAR(string) Wvar(string) SAMPLEvar(varname) ///
            [ID(string) ESTImand(string) REGime(string) METHOD(string) ///
             CONTRACT(string) TItle(string) SOURCE(string) ///
             RISKvar(string) PSEXACT(string) WEIGHTROLE(string)]

        local psvar = strtrim("`psvar'")
        local wvar = strtrim("`wvar'")
        local id = strtrim("`id'")
        local source = strtrim("`source'")
        if "`source'" == "" local source "ltmle"
        local riskvar = strtrim("`riskvar'")
        local psexact = strtrim("`psexact'")
        local weightrole = strtrim("`weightrole'")

        if "`psvar'" == "" {
            display as error "`source' contract does not identify a propensity score variable"
            display as error "  psdash combined requires a longitudinal propensity score variable"
            exit 198
        }
        if "`wvar'" == "" {
            display as error "`source' contract does not identify a weight variable"
            display as error "  psdash combined requires a longitudinal weight variable"
            exit 198
        }

        confirm variable `psvar'
        confirm numeric variable `psvar'
        confirm variable `wvar'
        confirm numeric variable `wvar'
        if "`id'" != "" {
            confirm variable `id'
        }

        quietly count if `samplevar'
        local N_input = r(N)

        * Producer risk set (msm: _msm_decision_risk). Rows outside it come
        * after the outcome or censoring: they carry no treatment decision, so
        * they are excluded by design rather than reported as incomplete.
        local n_outside_risk = 0
        if "`riskvar'" != "" {
            confirm numeric variable `riskvar'
            quietly count if `samplevar' & !inlist(`riskvar', 0, 1)
            if r(N) > 0 {
                display as error "risk-set indicator `riskvar' must be 0 or 1"
                display as error "  `r(N)' row(s) in the diagnostic sample have another value or are missing"
                exit 459
            }
            quietly count if `samplevar' & `riskvar' == 0
            local n_outside_risk = r(N)
            quietly replace `samplevar' = 0 if `riskvar' == 0
        }

        * Producer score marker (tte: _tte_psexact). Missing: the row has no
        * score because it is not a treatment decision, so it is outside the
        * risk set. 1: the score is an exact 0/1 set without a model, which is
        * not a failure of positivity.
        if "`psexact'" != "" {
            confirm numeric variable `psexact'
            quietly count if `samplevar' & !missing(`psexact') & !inlist(`psexact', 0, 1)
            if r(N) > 0 {
                display as error "constant-action marker `psexact' must be 0, 1, or missing"
                exit 459
            }
            quietly count if `samplevar' & missing(`psexact')
            local n_outside_risk = `n_outside_risk' + r(N)
            quietly replace `samplevar' = 0 if missing(`psexact')
        }

        quietly count if `samplevar' & missing(`treatment')
        local n_missing_treatment = r(N)
        quietly count if `samplevar' & missing(`period')
        local n_missing_period = r(N)
        quietly count if `samplevar' & missing(`psvar')
        local n_missing_ps = r(N)
        quietly count if `samplevar' & missing(`wvar')
        local n_missing_weight = r(N)

        markout `samplevar' `treatment' `period' `psvar' `wvar'

        quietly count if `samplevar'
        if r(N) == 0 {
            display as error "no observations in `source' diagnostic sample"
            exit 2000
        }
        local N = r(N)
        local n_excluded = `N_input' - `n_outside_risk' - `N'

        capture assert inlist(`treatment', 0, 1) if `samplevar'
        if _rc {
            display as error "`source' treatment variable must be binary (0/1)"
            exit 198
        }

        quietly count if `samplevar' & (`psvar' < 0 | `psvar' > 1)
        if r(N) > 0 {
            display as error "`source' propensity scores must be in [0,1]"
            exit 198
        }

        * Nonpositive inverse-probability weights are invalid and must be
        * rejected before any summary statistic is computed. A negative weight is
        * not a small diagnostic quirk -- it indicates a corrupted weighting
        * artifact, and the old code summarised it into a positive ESS at rc=0.
        quietly count if `samplevar' & `wvar' <= 0
        local _n_nonpositive_wt = r(N)
        quietly count if `samplevar' & `wvar' < 0
        local _n_neg_wt = r(N)
        if `_n_nonpositive_wt' > 0 {
            display as error "`source' weights must be strictly positive"
            display as error "  `_n_nonpositive_wt' observation(s) have a zero or negative longitudinal weight;"
            display as error "  nonpositive inverse-probability weights indicate a corrupted weighting artifact."
            display as error "  Re-run the producer ({cmd:`source'}) to regenerate valid weights."
            exit 198
        }

        * RB-10: exact-boundary PS (0 or 1) makes the inverse-probability weight
        * undefined; count them so the verdict can surface them.
        * Constant-action rows stay in the weight summaries, where the outcome
        * model uses them, but carry no estimated score: they leave the overlap
        * table and this count, as in tte's own propensity-score diagnostics.
        tempvar ps_sample
        quietly gen byte `ps_sample' = `samplevar'
        local n_constant_action = 0
        if "`psexact'" != "" {
            quietly count if `samplevar' & `psexact' == 1
            local n_constant_action = r(N)
            quietly replace `ps_sample' = 0 if `psexact' == 1
        }
        quietly count if `ps_sample' & (`psvar' == 0 | `psvar' == 1)
        local n_ps_boundary = r(N)

        quietly levelsof `period' if `samplevar', local(period_values)
        local n_periods : word count `period_values'
        if `n_periods' == 0 {
            display as error "no period values in `source' diagnostic sample"
            exit 2000
        }
        * Select each period by its sorted index, never by its decimal text:
        * a float period such as 0.1 is not equal to the double literal .1
        * that levelsof prints, so a text filter matched no row at all.
        tempvar period_idx
        quietly egen long `period_idx' = group(`period') if `samplevar'
        quietly summarize `period_idx', meanonly
        if r(max) != `n_periods' {
            display as error "period values could not be indexed exactly"
            display as error "  recode period values to distinct integer indices before running diagnostics"
            exit 459
        }
        * levelsof prints a float period at double precision (.1 becomes
        * .1000000014901161). Label each float period by its shortest %9.0g
        * text when that text reads back as exactly the same float; otherwise
        * keep the exact levelsof text.
        if "`: type `period''" == "float" {
            local _pv ""
            local _pv_exact = 1
            forvalues _j = 1/`n_periods' {
                quietly summarize `period' if `period_idx' == `_j', meanonly
                local _pt = strtrim(string(r(min), "%9.0g"))
                if float(real("`_pt'")) != r(min) local _pv_exact = 0
                local _pv "`_pv' `_pt'"
            }
            if `_pv_exact' local period_values = strtrim("`_pv'")
        }

        tempname overlap wtperiod ov_lo ov_hi ov_min_t ov_max_t ov_min_c ov_max_c
        matrix `overlap' = J(`n_periods', 12, .)
        matrix colnames `overlap' = N N_treated N_control mean_treated ///
            mean_control min_treated max_treated min_control max_control ///
            overlap_lower overlap_upper pct_outside

        matrix `wtperiod' = J(`n_periods', 9, .)
        matrix colnames `wtperiod' = N mean sd p95 p99 max ess_pct ///
            ess_treated_pct ess_control_pct

        tempvar period_sample
        quietly gen byte `period_sample' = 0

        local rownames ""
        * Missing until at least one period has both arms: with no estimable
        * period there is no outside-support share to report, not 0%.
        local max_pct_outside = .
        local max_weight_p99 = .
        * RB-10 (L1): a period with only one treatment arm present is NOT estimable
        * -- its overlap/outside-support is undefined, and folding a missing
        * pct_outside into max as if it were zero turns "cannot be assessed" into
        * "perfect support". Track estimable vs single-arm periods explicitly.
        * A period with constant-action rows only has no estimated score to
        * compare: it is counted apart, not as a missing arm.
        local n_constant_periods = 0
        local n_single_arm = 0
        local n_estimable = 0
        local min_period_ess = .
        local min_period_arm_ess = .
        local i = 0
        foreach p of local period_values {
            local ++i
            * RB-12: name the rows by the PERIOD VALUE, not by position. The old
            * `p1 p2 ...` sequence forced every consumer to join r(periods) by
            * position, and read as period 1, 2, ... even when the data start at
            * period 0 or skip values. strtoname() keeps the row name legal for
            * negative or non-integer period values.
            local _rowname = strtoname("p`p'")
            if strpos(" `rownames' ", " `_rowname' ") {
                display as error "period values produce duplicate matrix row names"
                display as error "  recode period values to distinct integer indices before running diagnostics"
                exit 198
            }
            local rownames "`rownames' `_rowname'"

            quietly count if `period_idx' == `i'
            local p_N = r(N)
            quietly count if `period_idx' == `i' & `treatment' == 1 & `ps_sample'
            local p_Nt = r(N)
            quietly count if `period_idx' == `i' & `treatment' == 0 & `ps_sample'
            local p_Nc = r(N)
            local p_Nps = `p_Nt' + `p_Nc'

            if `p_Nps' == 0 {
                local ++n_constant_periods
            }
            else if `p_Nt' == 0 | `p_Nc' == 0 {
                local ++n_single_arm
            }
            else {
                local ++n_estimable
            }

            local mean_t = .
            local min_t = .
            local max_t = .
            if `p_Nt' > 0 {
                quietly summarize `psvar' ///
                    if `period_idx' == `i' & `treatment' == 1 & `ps_sample', meanonly
                local mean_t : display %21x r(mean)
                local min_t : display %21x r(min)
                local max_t : display %21x r(max)
                scalar `ov_min_t' = r(min)
                scalar `ov_max_t' = r(max)
            }

            local mean_c = .
            local min_c = .
            local max_c = .
            if `p_Nc' > 0 {
                quietly summarize `psvar' ///
                    if `period_idx' == `i' & `treatment' == 0 & `ps_sample', meanonly
                local mean_c : display %21x r(mean)
                local min_c : display %21x r(min)
                local max_c : display %21x r(max)
                scalar `ov_min_c' = r(min)
                scalar `ov_max_c' = r(max)
            }

            scalar `ov_lo' = .
            scalar `ov_hi' = .
            local pct_outside = .
            if `p_Nt' > 0 & `p_Nc' > 0 {
                * The bounds are data values; compare the data with exact
                * scalars, not with their decimal macro text (a double does
                * not round-trip through it, which counted the bound-defining
                * observation outside its own support).
                scalar `ov_lo' = max(`ov_min_t', `ov_min_c')
                scalar `ov_hi' = min(`ov_max_t', `ov_max_c')
                quietly count if `period_idx' == `i' & `ps_sample' ///
                    & (`psvar' < `ov_lo' | `psvar' > `ov_hi')
                local n_outside = r(N)
                local pct_outside : display %21x (100 * `n_outside') / `p_Nps'
                if missing(`max_pct_outside') | `pct_outside' > `max_pct_outside' {
                    local max_pct_outside `pct_outside'
                }
            }

            matrix `overlap'[`i', 1] = `p_Nps'
            matrix `overlap'[`i', 2] = `p_Nt'
            matrix `overlap'[`i', 3] = `p_Nc'
            matrix `overlap'[`i', 4] = `mean_t'
            matrix `overlap'[`i', 5] = `mean_c'
            matrix `overlap'[`i', 6] = `min_t'
            matrix `overlap'[`i', 7] = `max_t'
            matrix `overlap'[`i', 8] = `min_c'
            matrix `overlap'[`i', 9] = `max_c'
            matrix `overlap'[`i', 10] = `ov_lo'
            matrix `overlap'[`i', 11] = `ov_hi'
            matrix `overlap'[`i', 12] = `pct_outside'

            * Use the same scaled weight moments as the overall summary;
            * squaring the original weights can overflow or underflow.
            quietly replace `period_sample' = `period_idx' == `i'
            _psdash_weights_stats, wvar(`wvar') treatment(`treatment') ///
                samplevar(`period_sample') n(`p_N')
            local wt_mean : display %21x r(mean_wt)
            local wt_sd = r(sd_wt)
            local wt_p95 : display %21x r(p95)
            local wt_p99 : display %21x r(p99)
            local wt_max : display %21x r(max_wt)
            local ess_pct : display %21x r(ess_pct)
            local ess_treated_pct : display %21x r(ess_pct_t)
            local ess_control_pct : display %21x r(ess_pct_c)
            if missing(`max_weight_p99') | `wt_p99' > `max_weight_p99' {
                local max_weight_p99 = `wt_p99'
            }
            if `ess_pct' < `min_period_ess' local min_period_ess `ess_pct'
            local min_period_arm_ess : display %21x min(`min_period_arm_ess', ///
                `ess_treated_pct', `ess_control_pct')

            matrix `wtperiod'[`i', 1] = `p_N'
            matrix `wtperiod'[`i', 2] = `wt_mean'
            matrix `wtperiod'[`i', 3] = `wt_sd'
            matrix `wtperiod'[`i', 4] = `wt_p95'
            matrix `wtperiod'[`i', 5] = `wt_p99'
            matrix `wtperiod'[`i', 6] = `wt_max'
            matrix `wtperiod'[`i', 7] = `ess_pct'
            matrix `wtperiod'[`i', 8] = `ess_treated_pct'
            matrix `wtperiod'[`i', 9] = `ess_control_pct'
        }
        matrix rownames `overlap' = `rownames'
        matrix rownames `wtperiod' = `rownames'

        _psdash_weights_stats, wvar(`wvar') treatment(`treatment') ///
            samplevar(`samplevar') n(`N')
        local mean_wt : display %21x r(mean_wt)
        local sd_wt = r(sd_wt)
        local min_wt : display %21x r(min_wt)
        local max_wt : display %21x r(max_wt)
        local cv = r(cv)
        local ess : display %21x r(ess)
        local ess_pct : display %21x r(ess_pct)
        local p1 : display %21x r(p1)
        local p5 : display %21x r(p5)
        local p50 : display %21x r(p50)
        local p95 : display %21x r(p95)
        local p99 : display %21x r(p99)
        local n_extreme = r(n_extreme)
        local pct_extreme : display %21x r(pct_extreme)

        if `"`macval(title)'"' == "" {
            local title "Longitudinal Propensity Score Diagnostics"
        }

        display as text _n as result `"`macval(title)'"'
        display as text "Source:        " as result "`source'"
        if "`method'" != "" {
            display as text "Method:        " as result "`method'"
        }
        if "`contract'" != "" {
            display as text "Contract:      " as result "`contract'"
        }
        if "`id'" != "" {
            display as text "ID variable:   " as result "`id'"
        }
        display as text "Period:        " as result "`period'"
        display as text "Treatment:     " as result "`treatment'"
        display as text "PS variable:   " as result "`psvar'"
        local _wrole_txt ""
        if "`weightrole'" == "analysis" {
            local _wrole_txt " (analysis weight used by the outcome model)"
            if "`source'" == "msm" local _wrole_txt " (analysis weight used by msm_fit)"
        }
        else if "`weightrole'" == "treatment" {
            local _wrole_txt " (treatment weight only, not the analysis weight)"
        }
        else if "`weightrole'" == "user-supplied" {
            local _wrole_txt " (user-supplied)"
        }
        display as text "Weight var:    " as result "`wvar'" as text "`_wrole_txt'"
        if "`estimand'" != "" {
            display as text "Estimand:      " as result strupper("`estimand'")
        }
        if "`regime'" != "" {
            display as text "Regime:        " as result "`regime'"
        }
        if "`riskvar'" != "" {
            display as text "Risk set:      " as result "`riskvar'" ///
                as text " (" as result `n_outside_risk' as text " row(s) outside excluded)"
        }
        if "`psexact'" != "" {
            display as text "Score marker:  " as result "`psexact'" ///
                as text " (" as result `n_outside_risk' as text " row(s) without a saved score excluded)"
        }
        display as text "Obs:           " as result %10.0fc `N'
        if `n_excluded' > 0 {
            display as text "Input rows:    " as result %10.0fc `N_input' ///
                as text " (" as result `n_excluded' as text " incomplete excluded)"
        }
        display as text "Periods:       " as result %10.0fc `n_periods'

        display as text _n "{hline 91}"
        display as text "Per-Period Propensity Score Overlap"
        display as text "{hline 91}"
        display as text %10s "Period" %9s "N" %9s "Treated" %9s "Control" ///
            %11s "Mean T" %11s "Mean C" %11s "Lower" %11s "Upper" %10s "% out"
        display as text "{hline 91}"
        local i = 0
        foreach p of local period_values {
            local ++i
            local p_N = `overlap'[`i', 1]
            local p_Nt = `overlap'[`i', 2]
            local p_Nc = `overlap'[`i', 3]
            local mean_t = `overlap'[`i', 4]
            local mean_c = `overlap'[`i', 5]
            local overlap_lower = `overlap'[`i', 10]
            local overlap_upper = `overlap'[`i', 11]
            local pct_outside = `overlap'[`i', 12]
            display as result %10.0g `p' %9.0fc `p_N' %9.0fc `p_Nt' ///
                %9.0fc `p_Nc' %11.4f `mean_t' %11.4f `mean_c' ///
                %11.4f `overlap_lower' %11.4f `overlap_upper' ///
                %10.2f `pct_outside'
        }
        display as text "{hline 91}"
        if `n_constant_action' > 0 {
            display as text "Constant-action rows: " as result `n_constant_action' ///
                as text " (exact 0/1 score set without a model)"
            display as text "  Not positivity violations. Left out of this table, kept in the weights."
            if `n_constant_periods' > 0 {
                display as text "  Periods with constant-action rows only: " ///
                    as result `n_constant_periods'
            }
        }

        display as text _n "{hline 104}"
        display as text "Contract Weight Distribution by Period"
        display as text "{hline 104}"
        display as text %10s "Period" %9s "N" %11s "Mean" %11s "SD" ///
            %11s "P95" %11s "P99" %11s "Max" %9s "ESS%" ///
            %10s "ESS% T" %10s "ESS% C"
        display as text "{hline 104}"
        local i = 0
        foreach p of local period_values {
            local ++i
            local p_N = `wtperiod'[`i', 1]
            local wt_mean = `wtperiod'[`i', 2]
            local wt_sd = `wtperiod'[`i', 3]
            local wt_p95 = `wtperiod'[`i', 4]
            local wt_p99 = `wtperiod'[`i', 5]
            local wt_max = `wtperiod'[`i', 6]
            local ess_pct_p = `wtperiod'[`i', 7]
            local ess_treated_pct_p = `wtperiod'[`i', 8]
            local ess_control_pct_p = `wtperiod'[`i', 9]
            display as result %10.0g `p' %9.0fc `p_N' %11.4f `wt_mean' ///
                %11.4f `wt_sd' %11.4f `wt_p95' %11.4f `wt_p99' ///
                %11.4f `wt_max' %9.2f `ess_pct_p' ///
                %10.2f `ess_treated_pct_p' %10.2f `ess_control_pct_p'
        }
        display as text "{hline 104}"

        display as text _n "{hline 55}"
        display as text "Overall Contract Weight Summary"
        display as text "{hline 55}"
        display as text "Mean:          " as result %10.4f `mean_wt'
        display as text "SD:            " as result %10.4f `sd_wt'
        display as text "Min/Max:       " as result %10.4f `min_wt' ///
            as text " / " as result %10.4f `max_wt'
        display as text "P1/P5:         " as result %10.4f `p1' ///
            as text " / " as result %10.4f `p5'
        display as text "P50/P95/P99:   " as result %10.4f `p50' ///
            as text " / " as result %10.4f `p95' ///
            as text " / " as result %10.4f `p99'
        display as text "CV:            " as result %10.4f `cv'
        display as text "ESS:           " as result %10.1fc `ess' ///
            as text " (" as result %5.1f `ess_pct' as text "%)"
        display as text "Weights >10:   " as result %10.0fc `n_extreme' ///
            as text " (" as result %5.1f `pct_extreme' as text "%)"
        display as text "{hline 55}"

        * RB-10: unified findings/verdict contract (RB-01 style) for the
        * longitudinal path. ANY finding forces a FAIL verdict and enters
        * r(warnings). A non-estimable (single-arm) period is itself a finding,
        * so the "0% outside / perfect support" illusion (L1) can no longer pass.
        local _pf ""
        local _pfn = 0
        if `n_excluded' > 0 {
            display as text "{err}Warning: `n_excluded' incomplete input row(s) excluded from longitudinal diagnostics.{txt}"
            local _pf `"`_pf' | `n_excluded' incomplete input row(s) excluded"'
            local ++_pfn
        }
        if `n_single_arm' > 0 {
            display as text "{err}Warning: `n_single_arm' period(s) have only one treatment arm (overlap not estimable).{txt}"
            local _pf `"`_pf' | `n_single_arm' single-arm period(s) (overlap not estimable)"'
            local ++_pfn
        }
        if `n_constant_periods' == `n_periods' {
            display as text "{err}Warning: no row has a model-estimated propensity score (overlap not assessed).{txt}"
            local _pf `"`_pf' | no model-estimated propensity score (overlap not assessed)"'
            local ++_pfn
        }
        if `max_pct_outside' > 10 & !missing(`max_pct_outside') {
            display as text "{err}Warning: at least one period has >10% outside common support.{txt}"
            local _pf `"`_pf' | max period `=string(`max_pct_outside',"%4.1f")'% outside common support"'
            local ++_pfn
        }
        if `ess_pct' < 50 {
            display as text "{err}Warning: overall ESS is below 50% of rows in the diagnostic sample.{txt}"
            local _pf `"`_pf' | overall ESS `=string(`ess_pct',"%4.1f")'% < 50%"'
            local ++_pfn
        }
        if `min_period_ess' < 50 & `min_period_ess' < . {
            display as text "{err}Warning: minimum per-period ESS is `=string(`min_period_ess',"%4.1f")'% (period collapse).{txt}"
            local _pf `"`_pf' | min per-period ESS `=string(`min_period_ess',"%4.1f")'% < 50%"'
            local ++_pfn
        }
        if `min_period_arm_ess' < 50 & `min_period_arm_ess' < . {
            display as text "{err}Warning: minimum period-by-arm ESS is `=string(`min_period_arm_ess',"%4.1f")'% (arm collapse).{txt}"
            local _pf `"`_pf' | min period-arm ESS `=string(`min_period_arm_ess',"%4.1f")'% < 50%"'
            local ++_pfn
        }
        if `n_extreme' > 0 {
            display as text "{err}Warning: `n_extreme' extreme weight(s) (>10) in the diagnostic sample.{txt}"
            local _pf `"`_pf' | `n_extreme' extreme weights > 10"'
            local ++_pfn
        }
        if `n_ps_boundary' > 0 {
            display as text "{err}Warning: `n_ps_boundary' observation(s) at an exact PS boundary violate strict positivity.{txt}"
            local _pf `"`_pf' | `n_ps_boundary' exact-PS-boundary positivity violation(s)"'
            local ++_pfn
        }
        local _pf = strtrim("`_pf'")
        if substr("`_pf'", 1, 1) == "|" local _pf = strtrim(substr("`_pf'", 2, .))
        local _verdict = cond(`_pfn' > 0, "FAIL", "PASS")
        if `_pfn' > 0 {
            display as text _n "Longitudinal support: " as text "{err}`_verdict'{txt}" ///
                as text " (" as result `_pfn' as text " finding(s))"
        }
        else {
            display as text _n "Longitudinal support: " as result "PASS" ///
                as text " (`n_estimable' estimable period(s))"
        }

        return clear
        return scalar N = `N'
        return scalar N_input = `N_input'
        return scalar N_complete = `N'
        return scalar n_excluded = `n_excluded'
        return scalar n_outside_risk = `n_outside_risk'
        return scalar n_constant_action = `n_constant_action'
        return scalar n_constant_periods = `n_constant_periods'
        return scalar n_missing_treatment = `n_missing_treatment'
        return scalar n_missing_period = `n_missing_period'
        return scalar n_missing_ps = `n_missing_ps'
        return scalar n_missing_weight = `n_missing_weight'
        return scalar N_periods = `n_periods'
        return scalar max_pct_outside = `max_pct_outside'
        return scalar mean_wt = `mean_wt'
        return scalar sd_wt = `sd_wt'
        return scalar min_wt = `min_wt'
        return scalar max_wt = `max_wt'
        return scalar cv = `cv'
        return scalar ess = `ess'
        return scalar ess_pct = `ess_pct'
        return scalar p1 = `p1'
        return scalar p5 = `p5'
        return scalar p50 = `p50'
        return scalar p95 = `p95'
        return scalar p99 = `p99'
        return scalar n_extreme = `n_extreme'
        return scalar pct_extreme = `pct_extreme'
        return scalar longitudinal = 1
        * RB-10: longitudinal verdict/warning contract + estimability ledger.
        return local verdict "`_verdict'"
        return scalar n_warnings = `_pfn'
        return local warnings `"`_pf'"'
        return scalar n_single_arm_periods = `n_single_arm'
        return scalar n_estimable_periods = `n_estimable'
        return scalar min_period_ess_pct = `min_period_ess'
        return scalar min_period_arm_ess_pct = `min_period_arm_ess'
        return scalar n_ps_boundary = `n_ps_boundary'
        return scalar n_neg_wt = `_n_neg_wt'
        return scalar n_nonpositive_wt = `_n_nonpositive_wt'
        return local periods "`period_values'"
        return local treatment "`treatment'"
        return local psvar "`psvar'"
        return local wvar "`wvar'"
        return local weight_role "`weightrole'"
        return local riskvar "`riskvar'"
        return local psexact "`psexact'"
        return local period "`period'"
        return local id "`id'"
        return local estimand "`estimand'"
        return local regime "`regime'"
        return local method "`method'"
        return local contract_version "`contract'"
        return local source "`source'"
        return matrix weights_by_period = `wtperiod'
        return matrix overlap_by_period = `overlap'
    }
    local rc = _rc
    set varabbrev `_vao'
    if `rc' exit `rc'
end
