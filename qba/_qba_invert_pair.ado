*! _qba_invert_pair Version 1.2.3  2026/12/16
*! Invert a pair of observed counts, Greenland (1996), equations 5–6
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: nclass

capture program drop _qba_invert_pair
program define _qba_invert_pair
    version 16.0
    local original = c(varabbrev)
    set varabbrev off
    capture noisily {
        syntax anything(name=pair), SE(string) SP(string) GENerate(namelist min=2 max=2) ///
            [SEROUNDed(string) SPROUNDed(string)]
        gettoken x y : pair
        local y = strtrim("`y'")
        gettoken pos neg : generate
        local neg = strtrim("`neg'")
        * serounded() and sprounded() mark rows whose rate was interpolated.
        if "`serounded'" == "" local serounded 0
        if "`sprounded'" == "" local sprounded 0
        tempvar total denom fractional first second near badmargin
        quietly generate double `total' = `x' + `y'
        * The larger valid rate is at least .5, so its complement is exact.
        quietly generate double `denom' = cond(`se' >= `sp', ///
            `sp' - (1 - `se'), `se' - (1 - `sp'))
        * Invert each equation directly to preserve small counts. For a
        * decimal boundary such as Sp=.9 and x:y=10:90, both the observed
        * proportion and corrected count must agree with zero correction.
        * A small numerator can be a large count after division by the
        * determinant when the rates are nearly unidentifiable.
        local plus "(`sp'*`x' - (1 - `sp')*`y')"
        local minus "(`se'*`y' - (1 - `se')*`x')"
        * Counts divided by a sampling or selection fraction and interpolated
        * rates are already rounded, so equality can miss a true zero. For
        * those rows allow a few rounding errors relative to the stratum total.
        * Whole counts and entered rates still use the exact comparison.
        local tol = sqrt(c(epsdouble))
        local noise = 4 * c(epsdouble)
        quietly generate byte `fractional' = `x' != floor(`x') | `y' != floor(`y')
        quietly generate double `first' = cond(`sp' < 1 & (`sp' == `y'/`total' | ///
            ((`fractional' | `sprounded') & `total' < . & abs(`plus') <= `noise'*`total')) & ///
            abs(`plus') <= `tol'*`x'*`denom', 0, `plus') / `denom'
        quietly generate double `second' = cond(`se' < 1 & (`se' == `x'/`total' | ///
            ((`fractional' | `serounded') & `total' < . & abs(`minus') <= `noise'*`total')) & ///
            abs(`minus') <= `tol'*`y'*`denom', 0, `minus') / `denom'
        quietly generate byte `near' = inrange(`denom', 0, `tol') & ///
            `se' < 1 & `sp' < 1 & `total' > 0 & `total' < .
        quietly count if `near'
        if r(N) {
            _qba_near_pair `x' `y', se(`se') sp(`sp') total(`total') ///
                denom(`denom') pos(`first') neg(`second') mask(`near')
        }
        * A nonnegative correction must preserve the stratum size. Screen
        * cancellation near singularity before either cell is saved or used.
        quietly generate byte `badmargin' = inrange(`denom', 0, `tol') & ///
            !missing(`first', `second', `total') & `first' >= 0 & `second' >= 0 & ///
            abs((`first' + `second') - `total') > 16 * c(epsdouble) * `total'
        quietly replace `first' = . if `badmargin'
        quietly replace `second' = . if `badmargin'
        if "`pos'" == "`x'" & "`neg'" == "`y'" {
            * stata-dev-ignore: unchecked-commit — both columns are private simulation draws. The caller screens invalid cells after applying all corrections.
            quietly replace `neg' = `second'
            * stata-dev-ignore: unchecked-commit — both outputs are temporary scratch columns. The caller screens invalid cells before counting usable draws or grid points.
            quietly replace `pos' = `first'
        }
        else {
            rename `first' `pos'
            rename `second' `neg'
        }
    }
    local rc = _rc
    set varabbrev `original'
    if `rc' exit `rc'
end
