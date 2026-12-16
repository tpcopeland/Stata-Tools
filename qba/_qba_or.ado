*! _qba_or Version 1.2.3  2026/12/16
*! Odds ratios for scalar and simulated tables, including extreme count scales
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass

capture program drop _qba_or
program define _qba_or, rclass
    version 16.0
    local original = c(varabbrev)
    set varabbrev off
    capture noisily {
        syntax anything(name=cells) [, GENerate(name)]
        foreach cell in a b c d {
            gettoken `cell' cells : cells
        }
        if "`d'" == "" | strtrim("`cells'") != "" exit 198

        * A zero numerator cell is a genuine zero only with a defined
        * denominator. Missing, negative and zero-denominator tables are invalid.
        local valid "(!missing(`a',`b',`c',`d') & `a'>=0 & `d'>=0 & `b'>0 & `c'>0)"
        local positive "(`a'>0 & `d'>0)"
        local numerator "(`a' * `d')"
        local denominator "(`b' * `c')"
        local direct "(`numerator' / `denominator')"
        * A subnormal row ratio also loses precision. Send those cases
        * directly to the logarithmic fallback before multiplying.
        local row1 "(`a' / `b')"
        local row0 "(`d' / `c')"
        local scaled "cond(`row1' < c(smallestdouble) | `row0' < c(smallestdouble), ., `row1' * `row0')"
        * exp() can flush a representable subnormal ratio to zero. A
        * half exponent followed by multiplication retains those values.
        local logratio "((ln(`a') - ln(`b')) + (ln(`d') - ln(`c')))"
        local logged "cond(`logratio' < ln(c(smallestdouble)), exp(`logratio'/2) * exp(`logratio'/2), exp(`logratio'))"
        * Use row ratios when a cross product overflows or loses precision
        * below the normal double range. The log form handles mixed scales.
        local tiny "(`numerator' < c(smallestdouble) | `denominator' < c(smallestdouble))"
        if "`generate'" == "" {
            tempname odds
            scalar `odds' = .
            if `valid' {
                if !`positive' scalar `odds' = 0
                else {
                    scalar `odds' = `direct'
                    if missing(`odds') | `tiny' scalar `odds' = `scaled'
                    if missing(`odds') | `odds' == 0 scalar `odds' = `logged'
                    if `odds' == 0 scalar `odds' = .
                }
            }
            return scalar or = `odds'
        }
        else {
            quietly generate double `generate' = cond(`positive', `direct', 0) if `valid'
            quietly replace `generate' = `scaled' if (missing(`generate') | `tiny') & `valid' & `positive'
            quietly replace `generate' = `logged' if (missing(`generate') | `generate' == 0) & `valid' & `positive'
            quietly replace `generate' = . if `generate' == 0 & `positive'
        }
    }
    local rc = _rc
    set varabbrev `original'
    if `rc' exit `rc'
end
