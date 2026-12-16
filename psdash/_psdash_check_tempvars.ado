*! _psdash_check_tempvars Version 1.9.6  2026/12/16
*! Protect caller data from Stata's automatic temporary-variable cleanup
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: nclass

program define _psdash_check_tempvars, nclass
    version 16.0
    local _vao = c(varabbrev)
    set varabbrev off
    capture noisily {
        * Stata can drop even a suffixed variable when a program using its
        * eight-character temporary prefix exits. Check before allocating any
        * panel temporaries. Earlier names belong to enclosing programs, e.g.
        * combined's per-arm predictions, and are outside this call's range.
        * Stata numbers temporary names upward in base 36 from the enclosing
        * program's last one, so only names within reach of one call matter:
        * 36^4 (1,679,616) names ahead. __MYFLAG1 lies over a billion ahead.
        capture unab candidates : __*
        if !_rc {
            tempname first
            tempname ahead
            foreach v of local candidates {
                if !ustrregexm("`v'", "^__[0-9A-Z]{6}") continue
                mata: st_numscalar("`ahead'", ///
                    frombase(36, substr("`v'", 3, 6)) - ///
                    frombase(36, substr("`first'", 3, 6)))
                if `ahead' >= 0 & `ahead' < 36^4 {
                    display as error "`v' conflicts with Stata's temporary variable names"
                    display as error "rename `v' before running psdash"
                    exit 110
                }
            }
        }
    }
    local rc = _rc
    set varabbrev `_vao'
    if `rc' exit `rc'
end
