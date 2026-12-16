*! _qba_adjust_ratio Version 1.2.3  2026/12/16
*! Confounding correction for simulated ratios and plot grids
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: nclass

capture program drop _qba_adjust_ratio
program define _qba_adjust_ratio
    version 16.0
    local original = c(varabbrev)
    set varabbrev off
    capture noisily {
        syntax varname(numeric) [if], P1(string) P0(string) RR(string) [FACTOR(name)]
        marksample touse, novarlist
        quietly count if `touse'
        if r(N) == 0 error 2000
        tempvar risk1 risk0 adjusted log_adjusted
        if "`factor'" == "" tempvar factor
        * Schneeweiss (2006), eq. 1a. The positive mixtures retain
        * small relative risks when prevalence is one.
        quietly generate double `risk1' = `p1' * `rr' + (1 - `p1') if `touse'
        quietly generate double `risk0' = `p0' * `rr' + (1 - `p0') if `touse'
        quietly generate double `factor' = `risk1' / `risk0' if `touse'
        quietly generate double `adjusted' = `varlist' / `factor' if `touse'
        * Combine the mixtures on the log scale if the intermediate
        * factor overflows or loses precision below the normal range.
        quietly generate double `log_adjusted' = ln(`varlist') + ln(`risk0') - ln(`risk1') ///
            if `touse' & `varlist' > 0 & (missing(`factor') | `factor' < c(smallestdouble))
        quietly replace `adjusted' = cond(`log_adjusted' < ln(c(smallestdouble)), ///
            exp(`log_adjusted' / 2) * exp(`log_adjusted' / 2), exp(`log_adjusted')) ///
            if !missing(`log_adjusted')
        quietly replace `adjusted' = 0 if `touse' & `varlist' == 0 & ///
            !missing(`risk1', `risk0') & `risk1' > 0 & `risk0' > 0
        quietly replace `varlist' = cond(`varlist' > 0 & `adjusted' == 0, ., `adjusted') if `touse'
    }
    local rc = _rc
    set varabbrev `original'
    if `rc' exit `rc'
end
