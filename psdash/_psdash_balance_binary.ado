*! _psdash_balance_binary Version 1.9.6  2026/12/16
*! Binary covariate balance statistics
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass
*! Internal helper

program define _psdash_balance_binary, rclass
    version 16.0
    local _vao = c(varabbrev)
    set varabbrev off

    capture noisily {
        syntax varlist(numeric), TREATment(varname numeric) SAMPLEvar(varname) ///
            THReshold(string) [Wvar(varname numeric) VRLo(string) VRHi(string) ///
            LABels(string asis)]

        return clear
        if "`vrlo'" == "" local vrlo 0.5
        if "`vrhi'" == "" local vrhi 2
        local nvars : word count `varlist'
        local has_adj = ("`wvar'" != "")

        * Readable row labels for factor-variable design columns (RB-03). When the
        * caller passes materialized fv tempvars, labels() carries the term names
        * (2.cat, c.x#c.z, ...) so matrix rownames and vr_na_vars stay readable.
        if `"`labels'"' == "" local labels `"`varlist'"'

        preserve
        quietly keep if `samplevar'
        * Break ties by the input order. Random tie-breaking changes the
        * low bits of cumulative weights and can flip a cutoff comparison.
        tempvar _seq
        quietly generate double `_seq' = _n

        quietly count if `treatment' == 1
        local n_treated = r(N)
        quietly count if `treatment' == 0
        local n_control = r(N)

        if `n_treated' < 2 | `n_control' < 2 {
            display as error "each treatment group must have at least 2 observations"
            exit 2001
        }

        tempname _awvar_c _awvar_t abs_smd_adj abs_smd_raw max_smd_adj
        tempname max_smd_raw mean_c mean_c_adj mean_t mean_t_adj
        tempname sd_pooled smd_adj smd_raw var_c var_c_adj
        tempname var_t var_t_adj
        tempname vr_raw vr_adj vr_i vr_adj_i dev_from_1 dev_adj
        tempname max_vr_raw max_vr_adj max_vr_raw_dev max_vr_adj_dev
        tempname balance_mat _svmin _svmax _origin
        matrix `balance_mat' = J(`nvars', 10, .)
        matrix colnames `balance_mat' = "Mean_T" "Mean_C" "SMD_Raw" "VR_Raw" "KS_Raw" "Mean_T_Adj" "Mean_C_Adj" "SMD_Adj" "VR_Adj" "KS_Adj"
        local rownames ""

        * RB-12: the panel sample marks out treatment/PS/weights but NOT the
        * covariates, so each covariate's SMD/VR/KS is computed on its own
        * available cases. Rows of one table can therefore rest on different N.
        * That is left as-is (marking out covariates would silently change the
        * diagnosed sample), but the incomplete covariates are counted and named
        * so the caller can footnote them instead of presenting the table as if
        * every row shared one N.
        local n_cov_incomplete = 0
        local cov_miss_vars ""
        local n_cov_min = `n_treated' + `n_control'

        if `has_adj' {
            tempvar _wt_cross _wt_norm
            local _wt_source "`wvar'"
            quietly gen double `_wt_norm' = .
            quietly gen double `_wt_cross' = .
            local wvar "`_wt_norm'"
        }

        local i = 1
        foreach var of local varlist {
            local rownames `"`rownames' `: word `i' of `labels''"'

            quietly count if missing(`var')
            if r(N) > 0 {
                local ++n_cov_incomplete
                local cov_miss_vars `"`cov_miss_vars' `: word `i' of `labels''"'
                local _n_this = `n_treated' + `n_control' - r(N)
                if `_n_this' < `n_cov_min' local n_cov_min = `_n_this'
            }

            * Binary variance depends on each arm's prevalence. The caller
            * lists these rows separately and excludes them from the VR verdict.
            * The two support points are data values: test membership against
            * exact scalars, not their decimal macro text, or a two-valued
            * double (e.g. a centred indicator) is misread as continuous.
            * Normalize on this covariate's available cases within each arm.
            * Means, unbiased variances and ECDFs share the same scaled weights.
            if `has_adj' {
                tempvar _wt_max
                quietly egen double `_wt_max' = max(cond(!missing(`var'), ///
                    `_wt_source', .)), by(`treatment')
                quietly replace `_wt_norm' = `_wt_source' / `_wt_max' ///
                    if !missing(`var')
                quietly replace `_wt_norm' = . if missing(`var')
                drop `_wt_max'
            }

            quietly summarize `var'
            local _n_nonmiss = r(N)
            scalar `_svmin' = r(min)
            scalar `_svmax' = r(max)
            quietly count if `var' != `_svmin' & `var' != `_svmax' & !missing(`var')
            local _isbin_`i' = (r(N) == 0 & `_svmin' != `_svmax')
            * A covariate constant on its available cases has no between-arm
            * difference and no variance. Its statistics are known exactly and
            * are posted below; summarize of a non-dyadic constant (0.3) can
            * drift by an ULP per arm and fake an imbalance.
            local _isconst = (`_n_nonmiss' > 0 & `_svmin' == `_svmax')
            * Keep group moments and SMDs in scalars through the verdict.
            * A common offset can dwarf the difference between group means.
            * Work on an indicator for two levels (Austin 2009), or subtract
            * the endpoint nearest zero when a continuous range is narrow.
            * For the weighted indicator, undo summarize's N/(N-1) inflation
            * to obtain p(1-p) without subtracting a rounded p from 1.
            * Keep the original variable for the ECDF and restore the units
            * of the means only after computing both SMDs and variance ratios.
            scalar `_origin' = 0
            local _x "`var'"
            if `_isbin_`i'' {
                tempvar _x
                quietly generate byte `_x' = (`var' == `_svmax') if !missing(`var')
            }
            else {
                if `_n_nonmiss' > 0 & !`_isconst' {
                    if `_svmin' > `_svmax' / 2 scalar `_origin' = `_svmin'
                    if `_svmax' < `_svmin' / 2 scalar `_origin' = `_svmax'
                    if `_origin' != 0 {
                        tempvar _x
                        quietly generate double `_x' = `var' - `_origin'
                    }
                }
                if `has_adj' {
                    * The unbiased weighted variance denominator is
                    * sum(w)^2 - sum(w^2) = 2 sum_i w_i sum_{j<i} w_j.
                    * Accumulate positive products so a dominant weight
                    * cannot round both sums on the left to the same value.
                    tempvar _running
                    quietly bysort `treatment' (`_seq'): generate double `_running' = sum(`wvar')
                    quietly by `treatment': replace `_wt_cross' = ///
                        cond(_n == 1, 0, 2 * `wvar' * `_running'[_n-1])
                    drop `_running'
                }
            }

            quietly summarize `_x' if `treatment' == 1
            local _n_t_var = r(N)
            scalar `mean_t' = r(mean)
            scalar `var_t' = cond(`_isbin_`i'', r(mean) * (1 - r(mean)), r(Var))

            quietly summarize `_x' if `treatment' == 0
            local _n_c_var = r(N)
            scalar `mean_c' = r(mean)
            scalar `var_c' = cond(`_isbin_`i'', r(mean) * (1 - r(mean)), r(Var))

            scalar `sd_pooled' = sqrt((`var_t' + `var_c') / 2)
            if `sd_pooled' > 0 {
                scalar `smd_raw' = (`mean_t' - `mean_c') / `sd_pooled'
            }
            else if `mean_t' != `mean_c' {
                scalar `smd_raw' = .
            }
            else {
                scalar `smd_raw' = 0
            }

            if `_n_t_var' > 1 & `_n_c_var' > 1 & ///
                    !missing(`var_t', `var_c') & `var_c' > 0 {
                scalar `vr_raw' = `var_t' / `var_c'
            }
            else if `_n_t_var' > 1 & `_n_c_var' > 1 & ///
                    !missing(`var_t', `var_c') & ///
                    `var_t' > 0 & `var_c' == 0 {
                * .a denotes an infinite ratio; both-zero remains undefined.
                scalar `vr_raw' = .a
            }
            else {
                scalar `vr_raw' = .
            }

            matrix `balance_mat'[`i', 1] = cond(`_isbin_`i'', ///
                (1 - `mean_t') * `_svmin' + `mean_t' * `_svmax', `_origin' + `mean_t')
            matrix `balance_mat'[`i', 2] = cond(`_isbin_`i'', ///
                (1 - `mean_c') * `_svmin' + `mean_c' * `_svmax', `_origin' + `mean_c')
            matrix `balance_mat'[`i', 3] = `smd_raw'
            matrix `balance_mat'[`i', 4] = `vr_raw'

            * Sort once per covariate and compute the raw and weighted empirical
            * CDFs directly. ksmirnov would sort the same data again, while the
            * adjusted statistic needs this order in any case.
            sort `var' `_seq'
            tempvar _last _cft_raw _cfc_raw _ksd_raw
            quietly by `var': gen byte `_last' = (_n == _N)
            local ks_raw = .
            if `_n_t_var' > 0 & `_n_c_var' > 0 {
                quietly gen double `_cft_raw' = ///
                    sum(cond(`treatment' == 1 & !missing(`var'), 1, 0)) / `_n_t_var'
                quietly gen double `_cfc_raw' = ///
                    sum(cond(`treatment' == 0 & !missing(`var'), 1, 0)) / `_n_c_var'
                quietly gen double `_ksd_raw' = ///
                    abs(`_cft_raw' - `_cfc_raw') if `_last' & !missing(`var')
                quietly summarize `_ksd_raw', meanonly
                if r(N) > 0 local ks_raw = r(max)
                drop `_cft_raw' `_cfc_raw' `_ksd_raw'
            }
            matrix `balance_mat'[`i', 5] = `ks_raw'

            if `has_adj' {
                quietly summarize `_x' [aw=`wvar'] if `treatment' == 1
                local _n_t_adj = r(N)
                local _wt_t = r(sum_w)
                scalar `mean_t_adj' = r(mean)
                scalar `_awvar_t' = cond(`_isbin_`i'', r(Var) * ((r(N)-1) / r(N)), r(Var))

                quietly summarize `_x' [aw=`wvar'] if `treatment' == 0
                local _n_c_adj = r(N)
                local _wt_c = r(sum_w)
                scalar `mean_c_adj' = r(mean)
                scalar `_awvar_c' = cond(`_isbin_`i'', r(Var) * ((r(N)-1) / r(N)), r(Var))

                scalar `var_t_adj' = .
                scalar `var_c_adj' = .
                if `_isbin_`i'' {
                    scalar `var_t_adj' = `_awvar_t'
                    scalar `var_c_adj' = `_awvar_c'
                }
                else {
                    quietly summarize `_wt_cross' ///
                        if `treatment' == 1 & !missing(`var'), meanonly
                    local _denom_t = r(sum)
                    quietly summarize `_wt_cross' ///
                        if `treatment' == 0 & !missing(`var'), meanonly
                    local _denom_c = r(sum)

                    * summarize [aw=] normalizes weights to N. Undo that
                    * normalization and apply the scale-invariant unbiased
                    * denominator sum(w)^2-sum(w^2).
                    if `_n_t_adj' > 1 & `_denom_t' > 0 & ///
                            !missing(`_awvar_t') {
                        scalar `var_t_adj' = `_awvar_t' * ///
                            ((`_n_t_adj' - 1) / `_n_t_adj') * ///
                            (`_wt_t'^2 / `_denom_t')
                    }
                    if `_n_c_adj' > 1 & `_denom_c' > 0 & ///
                            !missing(`_awvar_c') {
                        scalar `var_c_adj' = `_awvar_c' * ///
                            ((`_n_c_adj' - 1) / `_n_c_adj') * ///
                            (`_wt_c'^2 / `_denom_c')
                    }
                }

                * RB-12: `sd_pooled' is the UNWEIGHTED pooled SD, deliberately
                * reused for the adjusted column so raw and adjusted share a
                * scale (cobalt computes its denominator the same way; its pooled
                * default applies to the ATE only). This is NOT Austin & Stuart
                * (2015): their section 4.1.1 replaces EACH sample estimate with
                * its weighted equivalent, so their weighted SMD divides by a
                * weighted variance. The help used to cite them for this choice,
                * which had the attribution backwards. Keep the convention; do
                * not re-cite Austin & Stuart for it.
                if `sd_pooled' > 0 {
                    scalar `smd_adj' = (`mean_t_adj' - `mean_c_adj') / `sd_pooled'
                }
                else if `mean_t_adj' != `mean_c_adj' {
                    scalar `smd_adj' = .
                }
                else {
                    scalar `smd_adj' = 0
                }

                * As for the raw VR: an arm with a single weighted observation
                * has no variance to compare.
                if `_n_t_adj' > 1 & `_n_c_adj' > 1 & ///
                        !missing(`var_t_adj', `var_c_adj') & `var_c_adj' > 0 {
                    scalar `vr_adj' = `var_t_adj' / `var_c_adj'
                }
                else if `_n_t_adj' > 1 & `_n_c_adj' > 1 & ///
                        !missing(`var_t_adj', `var_c_adj') & ///
                        `var_t_adj' > 0 & `var_c_adj' == 0 {
                    * .a denotes an infinite ratio; both-zero remains undefined.
                    scalar `vr_adj' = .a
                }
                else {
                    scalar `vr_adj' = .
                }

                matrix `balance_mat'[`i', 6] = cond(`_isbin_`i'', ///
                    (1 - `mean_t_adj') * `_svmin' + `mean_t_adj' * `_svmax', `_origin' + `mean_t_adj')
                matrix `balance_mat'[`i', 7] = cond(`_isbin_`i'', ///
                    (1 - `mean_c_adj') * `_svmin' + `mean_c_adj' * `_svmax', `_origin' + `mean_c_adj')
                matrix `balance_mat'[`i', 8] = `smd_adj'
                matrix `balance_mat'[`i', 9] = `vr_adj'

                * Weighted Kolmogorov-Smirnov: sup_x |F1(x) - F0(x)| using the
                * weighted empirical CDF in each group. ksmirnov takes no weights,
                * so the weighted ECDF is built in the order already used above.
                local ks_adj = .
                if `_wt_t' > 0 & `_wt_c' > 0 {
                    tempvar _cft _cfc _ksd
                    quietly gen double `_cft' = ///
                        sum(cond(`treatment' == 1 & !missing(`var'), `wvar', 0)) / `_wt_t'
                    quietly gen double `_cfc' = ///
                        sum(cond(`treatment' == 0 & !missing(`var'), `wvar', 0)) / `_wt_c'
                    quietly gen double `_ksd' = ///
                        abs(`_cft' - `_cfc') if `_last' & !missing(`var')
                    quietly summarize `_ksd', meanonly
                    if r(N) > 0 local ks_adj = r(max)
                    drop `_cft' `_cfc' `_ksd'
                }
                matrix `balance_mat'[`i', 10] = `ks_adj'
            }
            * Constant covariate: exact values (see _isconst above). An arm
            * without available cases keeps its missing mean and statistics.
            if `_isconst' {
                if `_n_t_var' > 0 matrix `balance_mat'[`i', 1] = `_svmin'
                if `_n_c_var' > 0 matrix `balance_mat'[`i', 2] = `_svmin'
                if `_n_t_var' > 0 & `_n_c_var' > 0 {
                    matrix `balance_mat'[`i', 3] = 0
                    matrix `balance_mat'[`i', 5] = 0
                }
                matrix `balance_mat'[`i', 4] = .
                if `has_adj' {
                    if `_n_t_adj' > 0 matrix `balance_mat'[`i', 6] = `_svmin'
                    if `_n_c_adj' > 0 matrix `balance_mat'[`i', 7] = `_svmin'
                    if `_n_t_adj' > 0 & `_n_c_adj' > 0 {
                        matrix `balance_mat'[`i', 8] = 0
                    }
                    if `_wt_t' > 0 & `_wt_c' > 0 {
                        matrix `balance_mat'[`i', 10] = 0
                    }
                    matrix `balance_mat'[`i', 9] = .
                }
            }
            drop `_last'
            if "`_x'" != "`var'" drop `_x'

            local i = `i' + 1
        }
        matrix rownames `balance_mat' = `rownames'

        restore

        * v1.9.2: start the SMD/KS maxima missing, like the VR maxima, so a
        * covariate set with no defined SMD or KS returns missing, not a fake 0.
        scalar `max_smd_raw' = .
        scalar `max_smd_adj' = .
        * No assessable VR (every covariate two-level, constant or with an
        * undefined ratio) leaves the maximum missing rather than a fake 1.
        * The -1 start lets the first assessable VR, even exactly 1, register.
        scalar `max_vr_raw' = .
        scalar `max_vr_adj' = .
        scalar `max_vr_raw_dev' = -1
        scalar `max_vr_adj_dev' = -1
        local max_ks_raw = .
        local max_ks_adj = .
        local n_imbalanced = 0
        local n_vr_imbalanced_raw = 0
        local n_vr_imbalanced_adj = 0
        local n_binary_vr = 0
        local vr_na_vars ""

        forvalues i = 1/`nvars' {
            if !missing(`balance_mat'[`i', 3]) {
                scalar `abs_smd_raw' = abs(`balance_mat'[`i', 3])
                if missing(`max_smd_raw') | `abs_smd_raw' > `max_smd_raw' scalar `max_smd_raw' = `abs_smd_raw'
            }

            if `_isbin_`i'' {
                local n_binary_vr = `n_binary_vr' + 1
                local vr_na_vars "`vr_na_vars' `: word `i' of `rownames''"
            }
            else if (!missing(`balance_mat'[`i', 4]) | `balance_mat'[`i', 4] == .a) {
                scalar `vr_i' = `balance_mat'[`i', 4]
                scalar `dev_from_1' = cond(`vr_i' == 0 | `vr_i' == .a, .a, ///
                        max(abs(`vr_i' - 1), abs(1/`vr_i' - 1)))
                if `dev_from_1' > `max_vr_raw_dev' {
                    scalar `max_vr_raw' = `vr_i'
                    scalar `max_vr_raw_dev' = `dev_from_1'
                }
                if `vr_i' < `vrlo' | `vr_i' > `vrhi' {
                    local n_vr_imbalanced_raw = `n_vr_imbalanced_raw' + 1
                }
            }

            if !missing(`balance_mat'[`i', 5]) {
                local ks_i = `balance_mat'[`i', 5]
                if missing(`max_ks_raw') | `ks_i' > `max_ks_raw' local max_ks_raw = `ks_i'
            }

            if `has_adj' {
                if !missing(`balance_mat'[`i', 8]) {
                    scalar `abs_smd_adj' = abs(`balance_mat'[`i', 8])
                    if missing(`max_smd_adj') | `abs_smd_adj' > `max_smd_adj' scalar `max_smd_adj' = `abs_smd_adj'
                    if `abs_smd_adj' > `threshold' local n_imbalanced = `n_imbalanced' + 1
                }
                else {
                    local n_imbalanced = `n_imbalanced' + 1
                }

                if !missing(`balance_mat'[`i', 10]) {
                    local ks_a_i = `balance_mat'[`i', 10]
                    if missing(`max_ks_adj') | `ks_a_i' > `max_ks_adj' local max_ks_adj = `ks_a_i'
                }

                if !`_isbin_`i'' & (!missing(`balance_mat'[`i', 9]) | `balance_mat'[`i', 9] == .a) {
                    scalar `vr_adj_i' = `balance_mat'[`i', 9]
                    scalar `dev_adj' = cond(`vr_adj_i' == 0 | `vr_adj_i' == .a, .a, ///
                        max(abs(`vr_adj_i' - 1), abs(1/`vr_adj_i' - 1)))
                    if `dev_adj' > `max_vr_adj_dev' {
                        scalar `max_vr_adj' = `vr_adj_i'
                        scalar `max_vr_adj_dev' = `dev_adj'
                    }
                    * RB-08: count the ADJUSTED VR imbalance separately from raw.
                    * When weights are supplied the verdict must judge the weighted
                    * (adjusted) VR, not the raw VR -- probe B2 has raw VR in bounds
                    * while the adjusted VR is far outside them, and the old code
                    * counted only the raw VR, so the adjusted failure was invisible.
                    if `vr_adj_i' < `vrlo' | `vr_adj_i' > `vrhi' {
                        local n_vr_imbalanced_adj = `n_vr_imbalanced_adj' + 1
                    }
                }
            }
            else {
                if !missing(`balance_mat'[`i', 3]) {
                    if abs(`balance_mat'[`i', 3]) > `threshold' {
                        local n_imbalanced = `n_imbalanced' + 1
                    }
                }
                else {
                    local n_imbalanced = `n_imbalanced' + 1
                }
            }
        }

        return scalar n_treated = `n_treated'
        return scalar n_control = `n_control'
        return scalar max_smd_raw = `max_smd_raw'
        return scalar max_smd_adj = `max_smd_adj'
        return scalar max_vr_raw = `max_vr_raw'
        return scalar max_vr_adj = `max_vr_adj'
        return scalar max_ks_raw = `max_ks_raw'
        return scalar max_ks_adj = `max_ks_adj'
        return scalar n_imbalanced = `n_imbalanced'
        * RB-08: n_vr_imbalanced is the verdict-scale count of imbalanced covariates
        * (adjusted when weights are supplied, raw otherwise). Both raw and adjusted
        * counts are returned so the caller can report each unambiguously.
        local n_vr_imbalanced = cond(`has_adj', `n_vr_imbalanced_adj', `n_vr_imbalanced_raw')
        return scalar n_vr_imbalanced = `n_vr_imbalanced'
        return scalar n_vr_imbalanced_raw = `n_vr_imbalanced_raw'
        return scalar n_vr_imbalanced_adj = `n_vr_imbalanced_adj'
        return scalar n_binary_vr = `n_binary_vr'
        return local vr_na_vars = strtrim("`vr_na_vars'")
        * RB-12: per-covariate completeness of the balance table
        return scalar n_cov_incomplete = `n_cov_incomplete'
        return scalar n_cov_min = `n_cov_min'
        return local cov_miss_vars = strtrim(`"`cov_miss_vars'"')
        return matrix balance = `balance_mat'
    }
    local rc = _rc
    capture restore
    set varabbrev `_vao'
    if `rc' exit `rc'
end
