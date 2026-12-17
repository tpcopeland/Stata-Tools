*! _dataprobe_bandsparse Version 2.1.5  2026/12/17
*! Parse the contents of dataprobe bands()
*! Author: Timothy P Copeland, Karolinska Institutet
*! Program class: rclass

// bands() holds the sanity-band gates of a call, written as dataprobe
// options: expectn(), stat(), inrange(), coverage(), groupstat() (with
// band()), heaping() (with max()), and complete() (with min()).  Anything
// else is refused: an invariant family placed inside bands() would become
// a band and could be warned past under bandwarn.
program define _dataprobe_bandsparse, rclass
    version 16.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {
        local 0 `", `macval(0)'"'
        // a band typed with nothing in it, stat() say, would read as
        // omitted and the band would be dropped (2.1.5, R-DM-1)
        _datamap_emptyopt "bands()" "stat:4 inrange:7 coverage:8 groupstat:9 heaping:7 complete:8" `macval(0)'
        capture syntax [, EXPECTN(numlist integer max=2) STAT(string asis) ///
            INRANGE(string asis) COVERAGE(string asis) GROUPSTAT(string asis) ///
            HEAPING(string asis) COMPLETE(string asis)]
        if _rc {
            display as error "bands() accepts only expectn(), stat(), inrange(), coverage(), groupstat(), heaping(), and complete()"
            exit 198
        }
        if "`expectn'" == "" {
            // an omitted expectn() passes; expectn() with nothing in it stops
            syntax [, EXPECTN(real 0) STAT(string asis) ///
                INRANGE(string asis) COVERAGE(string asis) GROUPSTAT(string asis) ///
                HEAPING(string asis) COMPLETE(string asis)]
            local expectn ""
        }
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
    return local expectn "`expectn'"
    foreach o in stat inrange coverage groupstat heaping complete {
        return local `o' `"`macval(`o')'"'
    }
end
