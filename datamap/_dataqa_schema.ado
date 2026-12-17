*! _dataqa_schema Version 2.1.5  2026/12/17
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
        syntax , FILE(string) WHO(string) [SHARD PROJECT]
        mata: st_local("_show", subinstr(st_local("file"), "{", "{c -(}"))
        // Shards have a fixed schema. Older ledgers may lack later
        // additions. A merge also checks types of optional columns.
        local fields run stamp seq dataset scope family label variable grp kind status ///
            observed observed_num expected n_scope version signature masked mincell ///
            minshown obs_masked message phase worker
        local numbers seq observed_num n_scope masked mincell minshown obs_masked
        local required run seq dataset family label status kind observed observed_num
        if "`shard'" != "" local required `fields'
        local have ""
        if c(k) > 0 unab have : _all
        local present : list fields & have
        local check : list required | present
        foreach v of local check {
            if "`who'" != "merge" & "`v'" != "worker" & !`: list v in required' continue
            local type = cond(`: list v in numbers', "numeric", "string")
            capture confirm `type' variable `v', exact
            if _rc {
                display as error `"dataqa `who': `macval(_show)' is not a dataprobe ledger (expected `type' variable `v')"'
                exit 610
            }
        }
        if "`shard'" != "" {
            local extra : list have - fields
            if "`extra'" != "" {
                gettoken x1 : extra
                display as error `"dataqa `who': `macval(_show)' is not a ledger shard (variable `x1' is not a ledger column)"'
                exit 610
            }
        }
        if "`project'" != "" quietly keep `present'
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
