*! _qba_mc_summary Version 1.2.3  2026/12/16
*! Internal helper: Monte Carlo summary statistics
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass

capture program drop _qba_mc_summary
program define _qba_mc_summary, rclass
    version 16.0
    local _saved_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {

        syntax varname(numeric), Level(cilevel)

        quietly summarize `varlist'
        return scalar mean = r(mean)
        return scalar sd = r(sd)

        local alpha = (100 - `level') / 2
        * Request all three quantiles together so the draws are ordered once.
        quietly _pctile `varlist', percentiles(`alpha' 50 `=100-`alpha'')
        return scalar ci_lower = r(r1)
        return scalar median = r(r2)
        return scalar ci_upper = r(r3)

    }
    local rc = _rc
    set varabbrev `_saved_varabbrev'
    if `rc' exit `rc'
end
