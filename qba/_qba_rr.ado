*! _qba_rr Version 1.2.3  2026/12/16
*! Risk ratios for scalar and simulated tables, including extreme count scales
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass

capture program drop _qba_rr
program define _qba_rr, rclass
    version 16.0
    local original = c(varabbrev)
    set varabbrev off
    capture noisily {
        syntax anything(name=cells) [, GENerate(name)]
        foreach cell in a b c d {
            gettoken `cell' cells : cells
        }
        if "`d'" == "" | strtrim("`cells'") != "" exit 198

        * A risk ratio requires a populated exposed group and a positive
        * unexposed risk. Only a genuinely empty exposed case cell gives 0.
        local valid "(!missing(`a',`b',`c',`d') & `a'>=0 & `b'>0 & `c'>=0 & `d'>=0 & (`a'>0 | `c'>0))"
        local exposed "(`a' / (`a' + `c'))"
        local unexposed "(`b' / (`b' + `d'))"
        local direct "cond(`a' == 0, 0, `exposed' / `unexposed')"
        local tiny "(`exposed' < c(smallestdouble) | `unexposed' < c(smallestdouble))"

        * A margin can overflow and a risk can underflow even if their
        * ratio is representable. Scale each sum by its larger cell first.
        local log1 "(ln(`a') - ln(max(`a',`c')) - ln(1 + min(`a',`c') / max(`a',`c')))"
        local log0 "(ln(`b') - ln(max(`b',`d')) - ln(1 + min(`b',`d') / max(`b',`d')))"
        * exp() can flush a representable subnormal ratio to zero. A
        * half exponent followed by multiplication retains those values.
        local logratio "(`log1' - `log0')"
        local logged "cond(`logratio' < ln(c(smallestdouble)), exp(`logratio'/2) * exp(`logratio'/2), exp(`logratio'))"
        if "`generate'" == "" {
            tempname rr
            scalar `rr' = .
            if `valid' {
                scalar `rr' = `direct'
                if `a' > 0 & (missing(`rr') | `tiny') scalar `rr' = `logged'
                if `a' > 0 & `rr' == 0 scalar `rr' = .
            }
            return scalar rr = `rr'
        }
        else {
            quietly generate double `generate' = `direct' if `valid'
            quietly replace `generate' = `logged' if `a' > 0 & (missing(`generate') | `tiny') & `valid'
            quietly replace `generate' = . if `a' > 0 & `generate' == 0
        }
    }
    local rc = _rc
    set varabbrev `original'
    if `rc' exit `rc'
end
