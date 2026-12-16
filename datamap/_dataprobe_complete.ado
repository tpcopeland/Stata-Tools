*! _dataprobe_complete Version 2.1.4  2026/12/16
*! dataprobe complete(): complete cases over a varlist
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass

// Spec: varlist [, min(#)]
//
// Prints the masked complete-case count and share within the scope cond()
// (dataprobe calls it once per by() group, with scopein() the "in a/b"
// block of the group's rows, which every count reads).  Without min() it is a review
// item.  With min() the complete share must be at least min(), a gate whose
// kind the caller sets (invariant, or band inside bands()).
program define _dataprobe_complete, rclass
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    local nfail = 0
    local anymask = 0
    local vars ""
    local isgate = 0
    capture noisily {
        syntax , SPEC(string) [PARSEonly RF(name) KIND(string) GRP(string) ///
            PFX(string) MASK(integer 0) NSCOPE(real 0) COND(string) FORCE(integer 0) ///
            SCOPEIN(string)]
        * nscope() may be passed as missing (.)
        local head `"`spec'"'
        local opts ""
        local cp = strpos(`"`spec'"', ",")
        if `cp' {
            local head = substr(`"`spec'"', 1, `cp' - 1)
            local opts = substr(`"`spec'"', `cp' + 1, .)
        }
        unab cvars : `head'
        local 0 `", `opts'"'
        syntax [, MIN(string)]
        if `"`min'"' == "" {
            // an omitted min() makes this a review item; min() with nothing
            // in it is an error, not a gate quietly dropped
            syntax [, MIN(real -1)]
            local min ""
        }
        local isgate = (`"`min'"' != "")
        if `isgate' {
            capture confirm number `min'
            if _rc exit 198
            if !inrange(`min', 0, 1) {
                display as error "complete(): min() must be a share between 0 and 1"
                exit 198
            }
        }
        local vars "`cvars'"
        if "`parseonly'" == "" {
            if `"`cond'"' == "" local cond "1"
            tempvar cc
            quietly generate byte `cc' = (`cond') `scopein'
            foreach v of local cvars {
                quietly replace `cc' = 0 if missing(`v') `scopein'
            }
            quietly count if (`cond') `scopein'
            local n = r(N)
            quietly count if `cc' `scopein'
            local k = r(N)
            // a by() group whose size is withheld (missing nscope): a
            // complete count of the mask or more bounds that size
            local _hz = (`mask' > 0 & missing(`nscope'))
            _dataprobe_mshare `k' `n' `mask' `_hz'
            local kc "`r(cnt)'"
            local kp "`r(pcttxt)'"
            local om = r(masked)
            local kom = r(masked)
            local knum = r(num)
            _dataprobe_mcount `n' `mask'
            local ns "`r(s)'"
            if r(masked) local om = 1
            // dataprobe passes a missing nscope for a by() group whose size
            // is withheld; the share would give the size back
            if `mask' > 0 & missing(`nscope') {
                local ns "[suppressed]"
                local kp "[masked]"
                local om = 1
            }
            // force(1): the pooled-remainder test withholds this group's
            // count (dataprobe's _dataprobe_premask); a count already
            // printed <m or all but <m keeps that text, so [suppressed]
            // always stands for an exact count of the mask or more
            // force(2): a by() group whose size is withheld, in a profile
            // whose totals link the count to other blocks: any nonzero
            // count reads [suppressed], so it says only whether it is zero
            if `force' == 2 & `mask' > 0 & `k' >= 1 {
                local kc "[suppressed]"
                local kp "[masked]"
                local knum = .
                local om = 1
            }
            else if `force' & `mask' > 0 & !`kom' {
                local kc "[suppressed]"
                local kp "[masked]"
                local knum = .
                local om = 1
            }
            if `om' local anymask = 1
            local mins = .
            if `knum' < . & `k' >= 1 local mins = `k'
            local vtxt "`cvars'"
            if length("`vtxt'") > 60 local vtxt = substr("`vtxt'", 1, 57) + "..."
            // a masked share is left out rather than printed as ".%"
            local obs = "`kc' of `ns'" + cond(`om', "", " (`kp')")
            tempname share
            scalar `share' = cond(`n' > 0, `k' / `n', .)
            local onum "cond(`om', ., scalar(`share'))"
            local rmsg `"`pfx'complete(`vtxt'): `obs' complete"'
            display as text "  " as result `"`macval(rmsg)'"'
            frame post `rf' ("complete") ("review") (2) ("`vtxt'") ("`cvars'") ///
                (`"`macval(grp)'"') ("`obs'") (`onum') ("complete cases") ///
                (`nscope') ("") (`"`macval(rmsg)'"') (`mins') (`om')
            if `isgate' {
                _dataprobe_sharetxt `min'
                local mtxt "`r(text)'"
                local ok = (`n' > 0 & `share' >= `min')
                if !`ok' local ++nfail
                local gmsg `"`pfx'complete(`vtxt'): `obs' complete, expected >= `mtxt'"'
                frame post `rf' ("complete") ("`kind'") (`ok') ("`vtxt'") ("`cvars'") ///
                    (`"`macval(grp)'"') ("`obs'") (`onum') (">= `mtxt'") ///
                    (`nscope') ("") (`"`macval(gmsg)'"') (`mins') (`om')
            }
        }
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
    return local vars "`vars'"
    return scalar isgate = `isgate'
    return scalar nfail = `nfail'
    return scalar masked = `anymask'
end
