*! qba_selection Version 1.2.3  2026/12/16
*! Selection bias analysis for 2x2 tables
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass
* stata-dev-ignore-file: hardcoded-tempname — every fixed _name is created in the Monte Carlo scratch dataset after preserve + clear, so no caller variable exists to collide with, and restore discards them

/*
Corrects 2x2 table cell counts and measures of association (OR, RR)
for selection bias using selection probabilities for each cell.

Table layout:
              Exposed   Unexposed
  Cases         a          b
  Non-cases     c          d

Simple mode: fixed selection probabilities correct the table.

Probabilistic mode (reps()): Monte Carlo draws from distributions.
Percentiles of the resulting bias-adjusted measures form a SYSTEMATIC-ERROR
simulation interval (Fox, MacLehose & Lash 2023): they propagate uncertainty
in the selection probabilities only, and are not corrected confidence
intervals. There is no total-error arm here -- the reference code specifies
that pipeline for misclassification and confounding, not selection bias.

References:
  Fox MP, MacLehose RF, Lash TL. Applying Quantitative Bias Analysis to
    Epidemiologic Data. 2nd ed. Springer; 2021. Chapter 4.
  Greenland S. Basic methods for sensitivity analysis of biases.
    Int J Epidemiol. 1996;25(6):1107-1116.
  Fox MP, MacLehose RF, Lash TL. SAS and R code for probabilistic
    quantitative bias analysis for misclassified binary variables and
    binary unmeasured confounders. Int J Epidemiol. 2023;52(5):1624-1633.
    (systematic- vs total-error simulation intervals)
*/

capture program drop qba_selection
program define qba_selection, rclass
    version 16.0
    local _saved_varabbrev = c(varabbrev)
    set varabbrev off
    local restore_rng = 0
    local restore_data = 0
    capture noisily {

        * Validate the complete original grammar before reparsing raw bytes.
        * Scientific-notation locals from this first parse are discarded.
        local _raw_numeric_syntax : copy local 0
	    syntax , A(real) B(real) C(real) D(real) ///
	        SELa(real) SELb(real) SELc(real) SELd(real) ///
	        [MEAsure(string) ///
         Reps(integer 0) ///
         dist_sela(string) dist_selb(string) ///
         dist_selc(string) dist_seld(string) ///
	         Seed(integer -1) Level(cilevel) ///
	         SAving(string asis)]
        local 0 : copy local _raw_numeric_syntax
	    syntax , A(string asis) B(string asis) C(string asis) D(string asis) ///
	        SELa(string asis) SELb(string asis) SELc(string asis) SELd(string asis) ///
	        [MEAsure(string) ///
         Reps(integer 0) ///
         dist_sela(string) dist_selb(string) ///
         dist_selc(string) dist_seld(string) ///
	         Seed(string) Level(cilevel) ///
	         SAving(string asis)]

        local has_seed = (`"`seed'"' != "")
        * Keep raw continuous values after native type validation.
        foreach _numopt in a b c d sela selb selc seld {
            _qba_number `_numopt' ``_numopt''
        }

	    if missing(`reps') | `reps' < 0 {
	        display as error "reps() must be a nonnegative integer"
	        exit 198
	    }
	    * set seed folds a negative seed onto its absolute value, so the
	    * documented domain 0 to 2^31-1 is enforced rather than aliased.
	    if `has_seed' {
	        local seed = `seed'
	        if missing(`seed') | `seed' < 0 | `seed' > 2147483647 {
	            display as error "seed() must be an integer between 0 and 2147483647"
	            exit 198
	        }
	    }
	    if `reps' == 0 {
	        if `"`macval(saving)'"' != "" {
	            display as error "saving() requires reps()"
	            exit 198
	        }
	        if `"`dist_sela'"' != "" | `"`dist_selb'"' != "" | ///
	            `"`dist_selc'"' != "" | `"`dist_seld'"' != "" {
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

	    * Validate cell counts
	    foreach _cell in a b c d {
	        if missing(``_cell'') {
	            display as error "`_cell'() must be nonmissing"
	            exit 198
	        }
	        if ``_cell'' < 0 {
	            display as error "cell counts must be non-negative"
	            exit 198
	        }
	    }
	    if `a' + `b' + `c' + `d' == 0 {
	        display as error "cell counts must include at least one observation"
        exit 2000
    }

    * Validate selection probabilities
    foreach s in sela selb selc seld {
        if ``s'' <= 0 | ``s'' > 1 {
            display as error "`s'() must be in (0, 1]"
            exit 198
        }
    }

    * Defaults
    if "`measure'" == "" local measure "OR"
    local measure = strupper("`measure'")
    if !inlist("`measure'", "OR", "RR") {
        display as error "measure() must be OR or RR"
        exit 198
    }

    * Compute observed measure (guard division by zero)
    if "`measure'" == "OR" {
        _qba_or `a' `b' `c' `d'
        _qba_number obs_or r(or)
    }
    if "`measure'" == "RR" {
        _qba_rr `a' `b' `c' `d'
        _qba_number obs_rr r(rr)
    }

	    * SIMPLE BIAS ANALYSIS
    if `reps' == 0 {
        * Correct by dividing each cell by its selection probability
        _qba_number a_corr `a' / `sela'
        _qba_number b_corr `b' / `selb'
        _qba_number c_corr `c' / `selc'
        _qba_number d_corr `d' / `seld'

        * Corrected measures
        if "`measure'" == "OR" {
            _qba_or `a_corr' `b_corr' `c_corr' `d_corr'
            _qba_number corr_or r(or)
        }
        if "`measure'" == "RR" {
            _qba_rr `a_corr' `b_corr' `c_corr' `d_corr'
            _qba_number corr_rr r(rr)
        }

        * Selection bias factor is the cross-product ratio of probabilities.
        _qba_or `sela' `selb' `selc' `seld'
        _qba_number sbf r(or)

        * Display
        display as text ""
        display as text "{bf:Quantitative Bias Analysis: Selection Bias}"
        display as text ""

        display as text "{bf:Observed 2x2 table}"
        display as text "              Exposed   Unexposed"
        display as text "  Cases    " as result %10.1f `a' as result %10.1f `b'
        display as text "  Non-cases" as result %10.1f `c' as result %10.1f `d'
        display as text ""

        display as text "{bf:Selection probabilities}"
        display as text "              Exposed   Unexposed"
        display as text "  Cases    " as result %10.4f `sela' as result %10.4f `selb'
        display as text "  Non-cases" as result %10.4f `selc' as result %10.4f `seld'
        display as text ""

        display as text "{bf:Corrected 2x2 table}"
        display as text "              Exposed   Unexposed"
        display as text "  Cases    " as result %10.1f `a_corr' as result %10.1f `b_corr'
        display as text "  Non-cases" as result %10.1f `c_corr' as result %10.1f `d_corr'
        display as text ""

        display as text "{bf:Measures of association}"
        if "`measure'" == "OR" {
            display as text "  Observed OR:  " as result %9.4f `obs_or'
            display as text "  Corrected OR: " as result %9.4f `corr_or'
            if `obs_or' != 0 & `obs_or' < . & `corr_or' < . {
                _qba_number ratio `corr_or' / `obs_or'
            }
            else {
                local ratio .
            }
        }
        else {
            display as text "  Observed RR:  " as result %9.4f `obs_rr'
            display as text "  Corrected RR: " as result %9.4f `corr_rr'
            if `obs_rr' != 0 & `obs_rr' < . & `corr_rr' < . {
                _qba_number ratio `corr_rr' / `obs_rr'
            }
            else {
                local ratio .
            }
        }
        display as text "  Selection bias factor (OR scale): " as result %6.4f `sbf'
        if `ratio' < . {
            display as text "  Ratio (corrected/observed): " as result %6.4f `ratio'
        }

        * Store results
        return scalar a = `a'
        return scalar b = `b'
        return scalar c = `c'
        return scalar d = `d'
        return scalar corrected_a = `a_corr'
        return scalar corrected_b = `b_corr'
        return scalar corrected_c = `c_corr'
        return scalar corrected_d = `d_corr'
        if "`measure'" == "OR" {
            return scalar observed = `obs_or'
            return scalar corrected = `corr_or'
        }
        else {
            return scalar observed = `obs_rr'
            return scalar corrected = `corr_rr'
        }
        return scalar bias_factor = `sbf'
        if `ratio' < . {
            return scalar ratio = `ratio'
        }
        return scalar sela = `sela'
        return scalar selb = `selb'
        return scalar selc = `selc'
        return scalar seld = `seld'
        return local measure "`measure'"
        return local method "simple"
    }

	    * PROBABILISTIC BIAS ANALYSIS
    else {
        if `reps' < 100 {
            display as error "reps() must be at least 100"
            display as error ///
                "100 is a floor, not a stability guarantee; Fox, MacLehose & Lash (2023) use 10^5-10^6 replications"
            exit 198
        }

        * Defaults
        if "`dist_sela'" == "" local dist_sela "constant `sela'"
        if "`dist_selb'" == "" local dist_selb "constant `selb'"
        if "`dist_selc'" == "" local dist_selc "constant `selc'"
        if "`dist_seld'" == "" local dist_seld "constant `seld'"

        * Roll back even unseeded draws if a later distribution is invalid.
        local saved_rng `c(rngstate)'
        local restore_rng = 1
        if `has_seed' set seed `seed'
        preserve
        local restore_data = 1
        quietly {
            clear
            set obs `reps'
            _qba_require_distributions

	            gen byte _draw_invalid = 0
	            _qba_draw_checked, bundled dist(`"`dist_sela'"') gen(_sa) n(`reps') ///
	                invalid(_draw_invalid) lower(0) upper(1) loweropen
	            _qba_draw_checked, bundled dist(`"`dist_selb'"') gen(_sb) n(`reps') ///
	                invalid(_draw_invalid) lower(0) upper(1) loweropen
	            _qba_draw_checked, bundled dist(`"`dist_selc'"') gen(_sc) n(`reps') ///
	                invalid(_draw_invalid) lower(0) upper(1) loweropen
	            _qba_draw_checked, bundled dist(`"`dist_seld'"') gen(_sd) n(`reps') ///
	                invalid(_draw_invalid) lower(0) upper(1) loweropen
	            count if _draw_invalid == 1
	            local n_draw_invalid = r(N)

            gen double _a_corr = `a' / _sa
            gen double _b_corr = `b' / _sb
            gen double _c_corr = `c' / _sc
            gen double _d_corr = `d' / _sd

            if "`measure'" == "OR" {
                _qba_or _a_corr _b_corr _c_corr _d_corr, generate(_result)
            }
            else {
                _qba_rr _a_corr _b_corr _c_corr _d_corr, generate(_result)
            }

            * Greenland (1996) eq. (10) rescales each cell by its own
            * selection probability, so a zero observed cell stays zero and
            * a zero observed OR/RR maps to a corrected value of exactly 0,
            * as the simple route reports. Only an undefined (missing)
            * measure is invalid; a defined 0 is kept.
            replace _result = . if _draw_invalid == 1
            replace _result = . if _result < 0 | _result >= .

            count if _result < .
            local n_valid = r(N)
        }

        if `n_valid' == 0 {
            display as error "all Monte Carlo replicates produced invalid results"
            * Report a sparse table only when the required cells are zero.
            if "`measure'" == "OR" {
                if `b' == 0 | `c' == 0 {
                    display as error ///
                        "the observed OR is undefined (b() or c() is zero), so every corrected OR is undefined"
                }
            }
            else if `b' == 0 | (`a' == 0 & `c' == 0) {
                display as error ///
                    "the observed RR is undefined (zero unexposed cases or an empty exposure group), so every corrected RR is undefined"
            }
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
                keep _sa _sb _sc _sd _a_corr _b_corr _c_corr _d_corr _result
                rename _result corrected_`=strlower("`measure'")'
                rename _a_corr a_corr
                rename _b_corr b_corr
                rename _c_corr c_corr
                rename _d_corr d_corr
                rename _sa sel_a
                rename _sb sel_b
	                rename _sc sel_c
	                rename _sd sel_d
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

        * Display
        display as text ""
        display as text "{bf:Probabilistic Bias Analysis: Selection Bias}"
        display as text ""
        display as text "Replications: " as result %8.0fc `reps' ///
            as text "  (valid: " as result %8.0fc `n_valid' as text ")"
        display as text ""

        display as text "{bf:Observed 2x2 table}"
        display as text "              Exposed   Unexposed"
        display as text "  Cases    " as result %10.1f `a' as result %10.1f `b'
        display as text "  Non-cases" as result %10.1f `c' as result %10.1f `d'
        display as text ""

        if "`measure'" == "OR" {
            display as text "  Observed OR:  " as result %9.4f `obs_or'
        }
        else {
            display as text "  Observed RR:  " as result %9.4f `obs_rr'
        }
        display as text ""

        display as text "{bf:Corrected `measure' (Monte Carlo)}"
        display as text "  Median:   " as result %9.4f `mc_median'
        display as text "  Mean:     " as result %9.4f `mc_mean'
        display as text "  SD:       " as result %9.4f `mc_sd'
        display as text "  `level'% simulation interval: " as result %9.4f `mc_lo' ///
            as text " - " as result %9.4f `mc_hi'
        display as text "  (systematic error only: percentiles over bias-parameter draws,"
        display as text "   not a corrected confidence interval)"

        * Store results
        if "`measure'" == "OR" {
            return scalar observed = `obs_or'
        }
        else {
            return scalar observed = `obs_rr'
        }
        return scalar corrected = `mc_median'
        return scalar mean = `mc_mean'
        return scalar sd = `mc_sd'
        return scalar ci_lower = `mc_lo'
        return scalar ci_upper = `mc_hi'
        return scalar reps = `reps'
	        return scalar n_valid = `n_valid'
	        return local measure "`measure'"
	        return local method "probabilistic"
	        return local interval "systematic-error simulation interval"
        local restore_rng = 0
	        if `save_rc' {
	            display as error "saving() failed; analytical results are posted in r()"
	            exit `save_rc'
	        }
	    }

    }
    local rc = _rc
    if `restore_data' capture restore
    if `restore_rng' capture set rngstate `saved_rng'
    set varabbrev `_saved_varabbrev'
    if `rc' exit `rc'
end
