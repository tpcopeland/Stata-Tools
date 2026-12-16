*! _qba_plot_grid Version 1.2.3  2026/12/16
*! Evaluate one tornado curve or the full tipping grid in the plot's scratch data
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: nclass

capture program drop _qba_plot_grid
program define _qba_plot_grid
    version 16.0
    local _saved_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {
        syntax varname(numeric) [in], FAMILY(string) TYPE(string) MEASURE(string) ///
            A(string) B(string) C(string) D(string) OBSERVED(string) ///
            PARAM1(string) X(varname numeric) ///
            SE(string) SP(string) P1(string) P0(string) RRCD(string) ///
            [PARAM2(string) Y(varname numeric) ///
             SELA(string) SELB(string) SELC(string) SELD(string)]

        * A swept parameter reads its grid coordinate. Others stay scalar.
        foreach axis in 1 2 {
            local key "`param`axis''"
            if "`key'" == "" continue
            if "`key'" == "seca" local key "se"
            if "`key'" == "spca" local key "sp"
            if "`key'" == "rrud" local key "rrcd"
            if `axis' == 1 local `key' "`x'"
            else local `key' "`y'"
        }

        marksample touse, novarlist
        quietly count if `touse'
        if r(N) == 0 error 2000

        if "`family'" == "confound" {
            quietly replace `varlist' = `observed' if `touse'
            _qba_adjust_ratio `varlist' if `touse', p1(`p1') p0(`p0') rr(`rrcd')
        }
        else {
            tempvar ac bc cc dc
            if "`family'" == "misclass" {
                * Grid values between the entered endpoints are interpolated
                * and therefore rounded. The endpoints are exact.
                foreach rate in se sp {
                    local `rate'_rounded 0
                    if !inlist("``rate''", "`x'", "`y'") continue
                    tempvar `rate'_inside
                    summarize ``rate'' if `touse', meanonly
                    quietly generate byte ``rate'_inside' = ///
                        ``rate'' > r(min) & ``rate'' < r(max)
                    local `rate'_rounded ``rate'_inside'
                }
                local rounded "serounded(`se_rounded') sprounded(`sp_rounded')"
                if "`type'" == "exposure" {
                    _qba_invert_pair `a' `b', se(`se') sp(`sp') generate(`ac' `bc') `rounded'
                    _qba_invert_pair `c' `d', se(`se') sp(`sp') generate(`cc' `dc') `rounded'
                }
                else {
                    _qba_invert_pair `a' `c', se(`se') sp(`sp') generate(`ac' `cc') `rounded'
                    _qba_invert_pair `b' `d', se(`se') sp(`sp') generate(`bc' `dc') `rounded'
                }
                * When either rate is one, the other positive rate is
                * the determinant, even if adding it to one rounds to one.
                quietly replace `touse' = 0 if ///
                    cond(`se' == 1, `sp', cond(`sp' == 1, `se', `se' + `sp' - 1)) <= 0 | ///
                    missing(`ac', `bc', `cc', `dc') | min(`ac', `bc', `cc', `dc') <= 0
            }
            else {
                quietly generate double `ac' = `a' / `sela'
                quietly generate double `bc' = `b' / `selb'
                quietly generate double `cc' = `c' / `selc'
                quietly generate double `dc' = `d' / `seld'
            }
            tempvar effect
            if "`measure'" == "OR" {
                _qba_or `ac' `bc' `cc' `dc', generate(`effect')
            }
            else {
                _qba_rr `ac' `bc' `cc' `dc', generate(`effect')
            }
            quietly replace `varlist' = `effect' if `touse'
        }
    }
    local rc = _rc
    set varabbrev `_saved_varabbrev'
    if `rc' exit `rc'
end
