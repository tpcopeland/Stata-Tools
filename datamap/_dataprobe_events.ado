*! _dataprobe_events Version 2.1.3  2026/12/16
*! dataprobe events(): every level of a covariate carries enough events
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass

// Evaluated by dataprobe once per scope.  For each covariate and each of its
// nonmissing levels in scope, the sum of the event variable (restricted to
// the entry's own if condition) must be at least min().  A missing level is
// skipped because a model drops it; an explicit code such as 99 is a level.
//
// Records are posted to the record frame rf() in dataprobe's column order:
// fam kind ok label variable grp observed obsnum expected nscope scope msg
// minshown omasked.  One fail record per failing level; one pass record per
// covariate when every level passes.  A covariate with no nonmissing level
// in scope fails: nothing was tested.  scopein() ("in a/b", one by()
// group's block of rows) counts on a copy of those rows, so the sort by
// each covariate neither reads nor reorders the other groups' rows.
program define _dataprobe_events, rclass
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    local nfail = 0
    local anymask = 0
    local _evf_made = 0
    capture noisily {
        syntax , RF(name) EV(varname) EVCOND(string) VARS(varlist) MIN(string) ///
            COND(string) KIND(string) [GRP(string) SCOPE(string) PFX(string) ///
            MASK(integer 0) NSCOPE(real 0) EXCLuded(string) SCOPEIN(string)]
        local _evfr = c(frame)
        if `"`scopein'"' != "" {
            tempname _evf
            frame put * `scopein', into(`_evf')
            local _evf_made = 1
            local _evfr "`_evf'"
        }
        frame `_evfr' {
        _dataprobe_sharetxt `min' number
        local mtxt "`r(text)'"
        // a by() group whose size is withheld (missing nscope): an event
        // count of the mask or more bounds that size and is withheld too
        local _hz = (`mask' > 0 & missing(`nscope'))
        tempvar tot tg rr ord
        foreach v of local vars {
            capture drop `tot'
            capture drop `tg'
            capture drop `rr'
            capture drop `ord'
            // exclude(): a covariate's levels are its contents, so a level
            // is named by its rank among the in-scope levels, never its value
            local isexc : list v in excluded
            quietly bysort `v': egen double `tot' = total(`ev' * (`evcond')) ///
                if (`cond') & !missing(`v')
            // one tagged row per in-scope level; row numbers are taken after
            // the last sort so they address the rows as they now stand
            quietly egen byte `tg' = tag(`v') if (`cond') & !missing(`v')
            if `isexc' quietly egen long `ord' = group(`v') if (`cond') & !missing(`v')
            quietly generate long `rr' = _n
            quietly levelsof `rr' if `tg' == 1 & `tot' < `min', local(rows)
            local vlab : value label `v'
            capture confirm string variable `v'
            local isstr = (_rc == 0)
            local nf_v = 0
            foreach r of local rows {
                local k = `tot'[`r']
                if `isexc' local lev = "[excluded] level " + strtrim(string(`ord'[`r'], "%12.0f"))
                // a value or label is data: it moves through Mata, never
                // re-expanded ("a$b" stayed "aEXPANDED_B", 2026-11-17)
                else if `isstr' mata: st_local("lev", st_sdata(`r', st_local("v")))
                else {
                    local lev = strtrim(string(`v'[`r'], "%16.0g"))
                    if "`vlab'" != "" {
                        local ltxt : label `vlab' `=`v'[`r']', strict
                        mata: st_local("lev", st_local("lev") + (st_local("ltxt") != "" ? " (" + st_local("ltxt") + ")" : ""))
                    }
                }
                _dataprobe_mcount `k' `mask' . `_hz'
                local ks "`r(s)'"
                local knum = r(num)
                local km = r(masked)
                if `km' local anymask = 1
                local mins = cond(`km' | `k' < 1, ., `k')
                // the ledger records the level's value, not its label
                quietly _dataprobe_gtext `v', row(`r')
                local g `"`v' = `r(val)'"'
                if `isexc' {
                    local _ok = `ord'[`r']
                    local g `"`v' level `_ok'"'
                }
                if `"`grp'"' != "" local g `"`grp'; `g'"'
                mata: st_local("msg", st_local("pfx") + "events(" + st_local("ev") + "): " + ///
                    st_local("v") + " = " + st_local("lev") + " has " + st_local("ks") + ///
                    " events, expected >= " + st_local("mtxt"))
                // frame post expands its arguments again: msg from Mata
                frame post `rf' ("events") ("`kind'") (0) ("`ev'") ("`v'") ///
                    (`"`macval(g)'"') ("`ks' events") (`knum') (">= `mtxt'") ///
                    (`nscope') (`"`macval(scope)'"') ("") (`mins') (`km')
                frame `rf': mata: st_sstore(st_nobs(), "msg", st_local("msg"))
                local ++nfail
                local ++nf_v
            }
            quietly count if `tg' == 1
            if `nf_v' == 0 & r(N) == 0 {
                // no nonmissing level in scope: nothing was tested, and a
                // model would drop every row, so this is not a pass
                local g `"`v'"'
                if `"`grp'"' != "" local g `"`grp'; `g'"'
                local msg `"`pfx'events(`ev'): `v' has no nonmissing level in scope"'
                frame post `rf' ("events") ("`kind'") (0) ("`ev'") ("`v'") ///
                    (`"`macval(g)'"') ("no nonmissing levels") (.) (">= `mtxt'") ///
                    (`nscope') (`"`macval(scope)'"') (`"`macval(msg)'"') (.) (0)
                local ++nfail
            }
            else if `nf_v' == 0 {
                quietly summarize `tot' if `tg' == 1, meanonly
                local nlev = r(N)
                local k = cond(r(N) > 0, r(min), 0)
                _dataprobe_mcount `k' `mask' . `_hz'
                local ks "`r(s)'"
                local knum = r(num)
                local km = r(masked)
                if `km' local anymask = 1
                local mins = cond(`km' | `k' < 1, ., `k')
                local msg `"`pfx'events(`ev'): `v' has at least `ks' events in each of `nlev' levels"'
                frame post `rf' ("events") ("`kind'") (1) ("`ev'") ("`v'") ///
                    (`"`macval(grp)'"') ("min `ks' events") (`knum') (">= `mtxt'") ///
                    (`nscope') (`"`macval(scope)'"') (`"`macval(msg)'"') (`mins') (`km')
            }
        }
        }
    }
    local rc = _rc
    if `_evf_made' capture frame drop `_evf'
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
    return scalar nfail = `nfail'
    return scalar masked = `anymask'
end
