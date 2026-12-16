*! _qba_number Version 1.2.3  2026/12/16
*! Preserve a numeric expression in a caller local across Stata reparsing
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: nclass

capture program drop _qba_number
program define _qba_number
    version 16.0
    local original = c(varabbrev)
    set varabbrev off
    capture noisily {
        gettoken target expr : 0
        tempname value
        scalar `value' = `expr'
        * Stata prints subnormals with a leading 0 in %21x, but its
        * parser requires a leading 1. Use decimal only in this range.
        if `value' != 0 & abs(`value') < c(smallestdouble) {
            local literal = strtrim(string(`value', "%24.17e"))
        }
        else {
            local literal = regexr(string(`value', "%21x"), "^[+]", "")
        }
        * Parentheses protect hexadecimal exponents ending in d or e.
        c_local `target' "(`literal')"
    }
    local rc = _rc
    set varabbrev `original'
    if `rc' exit `rc'
end
