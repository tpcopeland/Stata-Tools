*! _dataprobe_sharetxt Version 2.1.3  2026/12/16
*! Display a gate's threshold without rounding away its identity
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass (internal helper)

// dataqa uses the expected text to identify reruns. Keep a percentage
// when it round-trips to the specified share. Otherwise, and for plain
// numbers, derive a round-tripping value from the number, not its spelling.
program define _dataprobe_sharetxt, rclass
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {
        args value mode
        local text ""
        if "`mode'" == "" {
            local pct = strtrim(string(100 * `value', "%9.3g"))
            if real("`pct'") / 100 == `value' local text "`pct'%"
        }
        if "`text'" == "" {
            local text = strtrim(string(`value', "%12.0g"))
            if real("`text'") != `value' {
                local text = strtrim(string(`value', "%21x"))
                forvalues d = 6/17 {
                    local t = strtrim(string(`value', "%24.`d'g"))
                    if real("`t'") == `value' {
                        local text "`t'"
                        continue, break
                    }
                }
            }
            if "`mode'" == "" local text "`text' (share)"
        }
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
    return local text "`text'"
end
