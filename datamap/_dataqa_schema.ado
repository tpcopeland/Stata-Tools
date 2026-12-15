*! _dataqa_schema Version 2.1.2  2026/12/15
*! Check the ledger fields required for run selection and supersession
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: nclass

// A sequence sorts calls within each worker. A missing sequence sorts
// last, and a mistyped worker column would combine independent workers.
program define _dataqa_schema, nclass
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {
        syntax , FILE(string) WHO(string)
        mata: st_local("_show", subinstr(st_local("file"), "{", "{c -(}"))
        foreach v in run seq dataset family label status kind observed observed_num worker {
            if "`v'" == "worker" {
                capture confirm variable worker, exact
                if _rc continue
            }
            local type = cond(inlist("`v'", "seq", "observed_num"), "numeric", "string")
            capture confirm `type' variable `v', exact
            if _rc {
                display as error `"dataqa `who': `macval(_show)' is not a dataprobe ledger (expected `type' variable `v')"'
                exit 610
            }
        }
        // The diagnostic report includes a row with an unknown call
        // number. _dataqa_latest never uses it to supersede another row.
        quietly count if (missing(seq) & "`who'" != "report") | ///
            (!missing(seq) & (seq < 1 | seq != floor(seq)))
        if r(N) {
            display as error `"dataqa `who': `macval(_show)' has invalid call numbers in seq"'
            exit 610
        }
        quietly count if !inlist(status, "pass", "fail", "warn", "review", "error")
        if r(N) {
            display as error `"dataqa `who': `macval(_show)' has `r(N)' row(s) with a status other than pass, fail, warn, review, or error"'
            exit 610
        }
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
end
