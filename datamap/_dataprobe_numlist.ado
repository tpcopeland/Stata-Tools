*! _dataprobe_numlist Version 2.1.5  2026/12/17
*! Validate gate bounds while retaining the precision of literal numbers
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass (internal helper)

program define _dataprobe_numlist, rclass
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {
        syntax , [TOL(string) BAND(string) MAX(string)]
        if `"`tol'"' != "" numlist `"`tol'"', max(2) range(>=0)
        else if `"`band'"' != "" numlist `"`band'"', min(2) max(2)
        else numlist `"`max'"', max(3) range(>=0 <=1)
        local values "`r(numlist)'"

        // numlist expands ranges but rounds long decimal literals. Keep
        // its canonical spelling unless that would move an explicit bound.
        local raw `"`tol'`band'`max'"'
        local n : word count `raw'
        if `n' == `: word count `values'' {
            local exact ""
            forvalues i = 1/`n' {
                local x : word `i' of `raw'
                local y : word `i' of `values'
                capture confirm number `x'
                if !_rc {
                    if `x' != `y' local y "`x'"
                }
                local exact "`exact' `y'"
            }
            local values = strtrim("`exact'")
        }
        return local values "`values'"
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
end
