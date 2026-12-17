*! _psdash_balance_multigroup Version 1.9.7  2026/12/17
*! Multi-group covariate balance statistics
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass
*! Internal helper

program define _psdash_balance_multigroup, rclass
    version 16.0
    local _vao = c(varabbrev)
    set varabbrev off

    capture noisily {
        syntax varlist(numeric), TREATment(varname numeric) SAMPLEvar(varname) ///
            LEVELS(string asis) REFerence(string) THReshold(string) ///
            [Wvar(varname numeric) VRLo(string) VRHi(string) LABels(string asis)]

        return clear
        if "`vrlo'" == "" local vrlo 0.5
        if "`vrhi'" == "" local vrhi 2
        local nvars : word count `varlist'
        local has_adj = ("`wvar'" != "")

        * Readable row labels for factor-variable design columns (RB-03); see the
        * binary helper. Falls back to the varlist tokens when labels() is absent.
        if `"`labels'"' == "" local labels `"`varlist'"'

        local contrasts ""
        local n_contrasts = 0
        foreach lev of local levels {
            if "`lev'" != "`reference'" {
                local contrasts "`contrasts' `lev'"
                local n_contrasts = `n_contrasts' + 1
            }
        }
        local contrasts = strtrim("`contrasts'")

        local ncols_raw = 5 * `n_contrasts'
        local ncols_adj = 0
        if `has_adj' {
            local ncols_adj = 5 * `n_contrasts'
        }
        local ncols = `ncols_raw' + `ncols_adj'

        preserve
        quietly keep if `samplevar'
        * Break ties by the input order. Random tie-breaking changes the
        * low bits of cumulative weights and can flip a cutoff comparison.
        tempvar _seq
        quietly generate double `_seq' = _n

        foreach lev of local levels {
            quietly count if `treatment' == `lev'
            local n_group_`lev' = r(N)
            if `n_group_`lev'' < 2 {
                display as error "group `lev' must have at least 2 observations"
                exit 2001
            }
        }

        tempname _awvar_a _awvar_ref abs_smd abs_smd_a max_smd_adj
        tempname max_smd_raw mean_a mean_a_adj mean_ref mean_ref_adj
        tempname sd_pooled smd_adj smd_raw var_a var_a_adj
        tempname var_ref var_ref_adj
        tempname vr_raw vr_adj vr_i vr_a_i dev_raw dev_adj
        tempname max_vr_raw max_vr_adj max_vr_raw_dev max_vr_adj_dev
        tempname balance_mat _svmin _svmax _origin
        matrix `balance_mat' = J(`nvars', `ncols', .)

        local colnames ""
        foreach clev of local contrasts {
            local colnames "`colnames' Mean_`clev' Mean_`reference' SMD_`clev'v`reference' VR_`clev'v`reference' KS_`clev'v`reference'"
        }
        if `has_adj' {
            foreach clev of local contrasts {
                local colnames "`colnames' MnAdj_`clev' MnAdj_`reference' SMDAdj_`clev'v`reference' VRAdj_`clev'v`reference' KSAdj_`clev'v`reference'"
            }
        }
        matrix colnames `balance_mat' = `colnames'
        local rownames ""

        * RB-12: see the binary helper. Covariates are not marked out of the panel
        * sample, so rows can rest on different N; count and name the incomplete
        * ones so the caller can footnote them.
        local n_cov_incomplete = 0
        local cov_miss_vars ""
        quietly count
        local _n_panel = r(N)
        local n_cov_min = `_n_panel'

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
                local _n_this = `_n_panel' - r(N)
                if `_n_this' < `n_cov_min' local n_cov_min = `_n_this'
            }

            * Flag two-level covariates for exclusion from the VR verdict.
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
            * Constant covariate: exact statistics are posted per contrast below
            * (summarize of a non-dyadic constant can drift by an ULP per arm).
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

            quietly summarize `_x' if `treatment' == `reference'
            local _n_ref_var = r(N)
            scalar `mean_ref' = r(mean)
            scalar `var_ref' = cond(`_isbin_`i'', r(mean) * (1 - r(mean)), r(Var))

            if `has_adj' {
                quietly summarize `_x' [aw=`wvar'] if `treatment' == `reference'
                local _n_ref_adj = r(N)
                local _wt_ref = r(sum_w)
                scalar `mean_ref_adj' = r(mean)
                scalar `_awvar_ref' = cond(`_isbin_`i'', r(Var) * ((r(N)-1) / r(N)), r(Var))
                scalar `var_ref_adj' = .

                if `_isbin_`i'' {
                    scalar `var_ref_adj' = `_awvar_ref'
                }
                else {
                    quietly summarize `_wt_cross' ///
                        if `treatment' == `reference' & !missing(`var'), meanonly
                    local _denom_ref = r(sum)
                    if `_n_ref_adj' > 1 & `_denom_ref' > 0 & ///
                            !missing(`_awvar_ref') {
                        scalar `var_ref_adj' = `_awvar_ref' * ///
                            ((`_n_ref_adj' - 1) / `_n_ref_adj') * ///
                            (`_wt_ref'^2 / `_denom_ref')
                    }
                }
            }

            * All pairwise KS contrasts share this covariate order and reference
            * empirical CDF. Build each once instead of re-sorting and rebuilding
            * the reference distribution for every treatment contrast.
            sort `var' `_seq'
            tempvar _last _cfref_raw
            quietly by `var': gen byte `_last' = (_n == _N)
            if `_n_ref_var' > 0 {
                quietly gen double `_cfref_raw' = ///
                    sum(cond(`treatment' == `reference' & !missing(`var'), 1, 0)) / ///
                    `_n_ref_var'
            }
            if `has_adj' {
                tempvar _cfref_adj
                if `_wt_ref' > 0 {
                    quietly gen double `_cfref_adj' = ///
                        sum(cond(`treatment' == `reference' & !missing(`var'), ///
                        `wvar', 0)) / `_wt_ref'
                }
            }

            local cnum = 0
            foreach clev of local contrasts {
                local cnum = `cnum' + 1
                local col_base = (`cnum' - 1) * 5

                quietly summarize `_x' if `treatment' == `clev'
                local _n_a_var = r(N)
                scalar `mean_a' = r(mean)
                scalar `var_a' = cond(`_isbin_`i'', r(mean) * (1 - r(mean)), r(Var))

                scalar `sd_pooled' = sqrt((`var_a' + `var_ref') / 2)
                if `sd_pooled' > 0 {
                    scalar `smd_raw' = (`mean_a' - `mean_ref') / `sd_pooled'
                }
                else if `mean_a' != `mean_ref' {
                    scalar `smd_raw' = .
                }
                else {
                    scalar `smd_raw' = 0
                }

                if `_n_a_var' > 1 & `_n_ref_var' > 1 & ///
                        !missing(`var_a', `var_ref') & `var_ref' > 0 {
                    scalar `vr_raw' = `var_a' / `var_ref'
                }
                else if `_n_a_var' > 1 & `_n_ref_var' > 1 & ///
                        !missing(`var_a', `var_ref') & ///
                        `var_a' > 0 & `var_ref' == 0 {
                    * .a denotes an infinite ratio; both-zero remains undefined.
                    scalar `vr_raw' = .a
                }
                else {
                    scalar `vr_raw' = .
                }

                local ks_raw = .
                if `_n_a_var' > 0 & `_n_ref_var' > 0 {
                    tempvar _cfa_raw _ksd_raw
                    quietly gen double `_cfa_raw' = ///
                        sum(cond(`treatment' == `clev' & !missing(`var'), 1, 0)) / ///
                        `_n_a_var'
                    quietly gen double `_ksd_raw' = ///
                        abs(`_cfa_raw' - `_cfref_raw') ///
                        if `_last' & !missing(`var')
                    quietly summarize `_ksd_raw', meanonly
                    if r(N) > 0 local ks_raw = r(max)
                    drop `_cfa_raw' `_ksd_raw'
                }

                matrix `balance_mat'[`i', `col_base' + 1] = cond(`_isbin_`i'', ///
                    (1 - `mean_a') * `_svmin' + `mean_a' * `_svmax', `_origin' + `mean_a')
                matrix `balance_mat'[`i', `col_base' + 2] = cond(`_isbin_`i'', ///
                    (1 - `mean_ref') * `_svmin' + `mean_ref' * `_svmax', `_origin' + `mean_ref')
                matrix `balance_mat'[`i', `col_base' + 3] = `smd_raw'
                matrix `balance_mat'[`i', `col_base' + 4] = `vr_raw'
                matrix `balance_mat'[`i', `col_base' + 5] = `ks_raw'

                if `has_adj' {
                    local adj_base = `ncols_raw' + (`cnum' - 1) * 5

                    quietly summarize `_x' [aw=`wvar'] if `treatment' == `clev'
                    local _n_a_adj = r(N)
                    local _wt_a = r(sum_w)
                    scalar `mean_a_adj' = r(mean)
                    scalar `_awvar_a' = cond(`_isbin_`i'', r(Var) * ((r(N)-1) / r(N)), r(Var))

                    scalar `var_a_adj' = .
                    if `_isbin_`i'' {
                        scalar `var_a_adj' = `_awvar_a'
                    }
                    else {
                        quietly summarize `_wt_cross' ///
                            if `treatment' == `clev' & !missing(`var'), meanonly
                        local _denom_a = r(sum)
                        if `_n_a_adj' > 1 & `_denom_a' > 0 & ///
                                !missing(`_awvar_a') {
                            scalar `var_a_adj' = `_awvar_a' * ///
                                ((`_n_a_adj' - 1) / `_n_a_adj') * ///
                                (`_wt_a'^2 / `_denom_a')
                        }
                    }

                    * RB-12: unweighted pooled SD reused for the adjusted column
                    * (cobalt convention), NOT the Austin & Stuart (2015) 4.1.1
                    * weighted variance. See the binary helper for the full note.
                    if `sd_pooled' > 0 {
                        scalar `smd_adj' = (`mean_a_adj' - `mean_ref_adj') / `sd_pooled'
                    }
                    else if `mean_a_adj' != `mean_ref_adj' {
                        scalar `smd_adj' = .
                    }
                    else {
                        scalar `smd_adj' = 0
                    }

                    * As for the raw VR: a single weighted observation in an
                    * arm leaves no variance to compare.
                    if `_n_a_adj' > 1 & `_n_ref_adj' > 1 & ///
                            !missing(`var_a_adj', `var_ref_adj') & `var_ref_adj' > 0 {
                        scalar `vr_adj' = `var_a_adj' / `var_ref_adj'
                    }
                    else if `_n_a_adj' > 1 & `_n_ref_adj' > 1 & ///
                            !missing(`var_a_adj', `var_ref_adj') & ///
                            `var_a_adj' > 0 & `var_ref_adj' == 0 {
                        * .a denotes an infinite ratio; both-zero remains undefined.
                        scalar `vr_adj' = .a
                    }
                    else {
                        scalar `vr_adj' = .
                    }

                    * Weighted Kolmogorov-Smirnov (contrast group vs reference)
                    local ks_adj = .
                    if `_wt_a' > 0 & `_wt_ref' > 0 {
                        tempvar _cfa _ksd
                        quietly gen double `_cfa' = ///
                            sum(cond(`treatment' == `clev' & !missing(`var'), `wvar', 0)) / `_wt_a'
                        quietly gen double `_ksd' = ///
                            abs(`_cfa' - `_cfref_adj') if `_last' & !missing(`var')
                        quietly summarize `_ksd', meanonly
                        if r(N) > 0 local ks_adj = r(max)
                        drop `_cfa' `_ksd'
                    }

                    matrix `balance_mat'[`i', `adj_base' + 1] = cond(`_isbin_`i'', ///
                        (1 - `mean_a_adj') * `_svmin' + `mean_a_adj' * `_svmax', `_origin' + `mean_a_adj')
                    matrix `balance_mat'[`i', `adj_base' + 2] = cond(`_isbin_`i'', ///
                        (1 - `mean_ref_adj') * `_svmin' + `mean_ref_adj' * `_svmax', `_origin' + `mean_ref_adj')
                    matrix `balance_mat'[`i', `adj_base' + 3] = `smd_adj'
                    matrix `balance_mat'[`i', `adj_base' + 4] = `vr_adj'
                    matrix `balance_mat'[`i', `adj_base' + 5] = `ks_adj'
                }
                * Constant covariate: exact values. An arm without available
                * cases keeps its missing mean and statistics.
                if `_isconst' {
                    if `_n_a_var' > 0 matrix `balance_mat'[`i', `col_base' + 1] = `_svmin'
                    if `_n_ref_var' > 0 matrix `balance_mat'[`i', `col_base' + 2] = `_svmin'
                    if `_n_a_var' > 0 & `_n_ref_var' > 0 {
                        matrix `balance_mat'[`i', `col_base' + 3] = 0
                        matrix `balance_mat'[`i', `col_base' + 5] = 0
                    }
                    matrix `balance_mat'[`i', `col_base' + 4] = .
                    if `has_adj' {
                        if `_n_a_adj' > 0 matrix `balance_mat'[`i', `adj_base' + 1] = `_svmin'
                        if `_n_ref_adj' > 0 matrix `balance_mat'[`i', `adj_base' + 2] = `_svmin'
                        if `_n_a_adj' > 0 & `_n_ref_adj' > 0 {
                            matrix `balance_mat'[`i', `adj_base' + 3] = 0
                        }
                        if `_wt_a' > 0 & `_wt_ref' > 0 {
                            matrix `balance_mat'[`i', `adj_base' + 5] = 0
                        }
                        matrix `balance_mat'[`i', `adj_base' + 4] = .
                    }
                }
            }
            if `_n_ref_var' > 0 drop `_cfref_raw'
            if `has_adj' {
                if `_wt_ref' > 0 drop `_cfref_adj'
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
        * No assessable VR leaves the maximum missing rather than a fake 1;
        * the -1 start lets the first assessable VR, even exactly 1, register.
        scalar `max_vr_raw' = .
        scalar `max_vr_adj' = .
        scalar `max_vr_raw_dev' = -1
        scalar `max_vr_adj_dev' = -1
        local max_ks_raw = .
        local max_ks_adj = .
        local n_imbalanced = 0
        * RB-08: count imbalanced COVARIATES (the documented unit), not pairwise
        * contrasts. A single covariate with two out-of-bounds contrasts is one
        * imbalanced covariate; the contrast tally is returned separately. Raw and
        * adjusted are counted independently so the weighted verdict judges the
        * adjusted VR.
        local n_vr_imbalanced_raw = 0
        local n_vr_imbalanced_adj = 0
        local n_vr_contrasts_raw = 0
        local n_vr_contrasts_adj = 0
        local n_binary_vr = 0
        local vr_na_vars ""

        forvalues i = 1/`nvars' {
            local worst_smd_raw_i = 0
            local worst_smd_adj_i = 0
            local cov_imbalanced = 0
            local cov_vr_raw_i = 0
            local cov_vr_adj_i = 0

            if `_isbin_`i'' {
                local n_binary_vr = `n_binary_vr' + 1
                local vr_na_vars "`vr_na_vars' `: word `i' of `rownames''"
            }

            local cnum = 0
            foreach clev of local contrasts {
                local cnum = `cnum' + 1
                local col_smd_raw = (`cnum' - 1) * 5 + 3
                local col_vr_raw = (`cnum' - 1) * 5 + 4
                local col_ks_raw = (`cnum' - 1) * 5 + 5

                if !missing(`balance_mat'[`i', `col_smd_raw']) {
                    scalar `abs_smd' = abs(`balance_mat'[`i', `col_smd_raw'])
                    if `abs_smd' > `worst_smd_raw_i' local worst_smd_raw_i = `abs_smd'
                    if missing(`max_smd_raw') | `abs_smd' > `max_smd_raw' scalar `max_smd_raw' = `abs_smd'
                }

                if !`_isbin_`i'' & (!missing(`balance_mat'[`i', `col_vr_raw']) | `balance_mat'[`i', `col_vr_raw'] == .a) {
                    scalar `vr_i' = `balance_mat'[`i', `col_vr_raw']
                    scalar `dev_raw' = cond(`vr_i' == 0 | `vr_i' == .a, .a, ///
                        max(abs(`vr_i' - 1), abs(1/`vr_i' - 1)))
                    if `dev_raw' > `max_vr_raw_dev' {
                        scalar `max_vr_raw' = `vr_i'
                        scalar `max_vr_raw_dev' = `dev_raw'
                    }
                    if `vr_i' < `vrlo' | `vr_i' > `vrhi' {
                        local cov_vr_raw_i = 1
                        local n_vr_contrasts_raw = `n_vr_contrasts_raw' + 1
                    }
                }

                if !missing(`balance_mat'[`i', `col_ks_raw']) {
                    local ks_i = `balance_mat'[`i', `col_ks_raw']
                    if missing(`max_ks_raw') | `ks_i' > `max_ks_raw' local max_ks_raw = `ks_i'
                }

                if `has_adj' {
                    local col_ks_adj = `ncols_raw' + (`cnum' - 1) * 5 + 5
                    if !missing(`balance_mat'[`i', `col_ks_adj']) {
                        local ks_a_i = `balance_mat'[`i', `col_ks_adj']
                        if missing(`max_ks_adj') | `ks_a_i' > `max_ks_adj' local max_ks_adj = `ks_a_i'
                    }
                    local col_smd_adj = `ncols_raw' + (`cnum' - 1) * 5 + 3
                    if !missing(`balance_mat'[`i', `col_smd_adj']) {
                        scalar `abs_smd_a' = abs(`balance_mat'[`i', `col_smd_adj'])
                        if `abs_smd_a' > `worst_smd_adj_i' local worst_smd_adj_i = `abs_smd_a'
                        if missing(`max_smd_adj') | `abs_smd_a' > `max_smd_adj' scalar `max_smd_adj' = `abs_smd_a'
                        if `abs_smd_a' > `threshold' local cov_imbalanced = 1
                    }
                    else {
                        local cov_imbalanced = 1
                    }
                    * RB-08: read the ADJUSTED VR contrast (weighted verdict scale).
                    local col_vr_adj = `ncols_raw' + (`cnum' - 1) * 5 + 4
                    if !`_isbin_`i'' & (!missing(`balance_mat'[`i', `col_vr_adj']) | `balance_mat'[`i', `col_vr_adj'] == .a) {
                        scalar `vr_a_i' = `balance_mat'[`i', `col_vr_adj']
                        scalar `dev_adj' = cond(`vr_a_i' == 0 | `vr_a_i' == .a, .a, ///
                        max(abs(`vr_a_i' - 1), abs(1/`vr_a_i' - 1)))
                        if `dev_adj' > `max_vr_adj_dev' {
                            scalar `max_vr_adj' = `vr_a_i'
                            scalar `max_vr_adj_dev' = `dev_adj'
                        }
                        if `vr_a_i' < `vrlo' | `vr_a_i' > `vrhi' {
                            local cov_vr_adj_i = 1
                            local n_vr_contrasts_adj = `n_vr_contrasts_adj' + 1
                        }
                    }
                }
                else {
                    if !missing(`balance_mat'[`i', `col_smd_raw']) {
                        if abs(`balance_mat'[`i', `col_smd_raw']) > `threshold' {
                            local cov_imbalanced = 1
                        }
                    }
                    else {
                        local cov_imbalanced = 1
                    }
                }
            }

            if `cov_imbalanced' local n_imbalanced = `n_imbalanced' + 1
            if `cov_vr_raw_i' local n_vr_imbalanced_raw = `n_vr_imbalanced_raw' + 1
            if `cov_vr_adj_i' local n_vr_imbalanced_adj = `n_vr_imbalanced_adj' + 1
        }

        * RB-08: verdict-scale VR counts (adjusted when weighted, raw otherwise);
        * n_vr_imbalanced counts covariates, n_vr_contrasts_imbalanced counts the
        * pairwise contrasts underneath them.
        local n_vr_imbalanced = cond(`has_adj', `n_vr_imbalanced_adj', `n_vr_imbalanced_raw')
        local n_vr_contrasts_imbalanced = cond(`has_adj', `n_vr_contrasts_adj', `n_vr_contrasts_raw')

        foreach lev of local levels {
            return scalar n_group_`lev' = `n_group_`lev''
        }
        return scalar n_contrasts = `n_contrasts'
        return scalar ncols_raw = `ncols_raw'
        return scalar ncols = `ncols'
        return scalar max_smd_raw = `max_smd_raw'
        return scalar max_smd_adj = `max_smd_adj'
        return scalar max_vr_raw = `max_vr_raw'
        return scalar max_vr_adj = `max_vr_adj'
        return scalar max_ks_raw = `max_ks_raw'
        return scalar max_ks_adj = `max_ks_adj'
        return scalar n_imbalanced = `n_imbalanced'
        return scalar n_vr_imbalanced = `n_vr_imbalanced'
        return scalar n_vr_imbalanced_raw = `n_vr_imbalanced_raw'
        return scalar n_vr_imbalanced_adj = `n_vr_imbalanced_adj'
        return scalar n_vr_contrasts_imbalanced = `n_vr_contrasts_imbalanced'
        return scalar n_vr_contrasts_raw = `n_vr_contrasts_raw'
        return scalar n_vr_contrasts_adj = `n_vr_contrasts_adj'
        return scalar n_binary_vr = `n_binary_vr'
        return local vr_na_vars = strtrim("`vr_na_vars'")
        return local contrasts "`contrasts'"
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
