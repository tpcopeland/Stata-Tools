*! test_eplot_data_review.do  2026/12/15
*! Data and frame mode regressions for eplot
*! Author: Timothy P Copeland, Karolinska Institutet

version 16.0
clear all
do "`c(pwd)'/_eplot_qa_common.do"
quietly _eplot_qa_bootstrap
do "`c(pwd)'/_qa_state.do"
discard
which eplot

input double(estimate ll ul weight pl ph) str8 label
2 1 3 0 -500 500 "First"
4 3 5 1 -600 600 "Second"
end
frame copy default source
local tests 0
local pass 0

**# Matching ambient metadata may not override explicit options
local ++tests
capture noisily {
    char _dta[_eplot_frameauto] "caller weights"
    global EPLOT_FRAMEAUTO_TOKEN "caller"
    qa_state_snapshot, tag(ep_explicit)
    capture noisily eplot estimate ll ul, weights(weight) nodraw
    local rc = _rc
    qa_state_compare, tag(ep_explicit)
    assert `rc' == 198
}
if !_rc local ++pass

**# Auto-detected weights must preserve caller state, including on failure
foreach path in success error {
    local ++tests
    capture noisily {
        global EPLOT_FRAMEAUTO_TOKEN "caller"
        local opt = cond("`path'" == "error", "boxscale(0)", "")
        qa_state_snapshot, tag(ep_`path')
        capture noisily eplot, frame(source) `opt' nodraw
        local rc = _rc
        qa_state_compare, tag(ep_`path')
        if "`path'" == "error" {
            assert `rc' == 198
        }
        else {
            assert `rc' == 0
            assert r(k) == 2
            assert strpos(`"`r(cmd)'"', "[aw=") == 0
        }
    }
    if !_rc local ++pass
}
macro drop EPLOT_FRAMEAUTO_TOKEN
char _dta[_eplot_frameauto]

**# Source identities can differ after byte 244
generate str300 longlabel = 244 * "z" + label
local ++tests
capture noisily {
    eplot estimate ll ul, labels(longlabel) export(longout) nodraw
    frame longout: assert label == 244 * "z" + cond(_n == 1, "First", "Second")
}
if !_rc local ++pass

local ++tests
capture noisily {
    frame source: generate strL longlabel = 244 * "z" + label
    local wanted = longlabel[2]
    local removed = longlabel[1]
    eplot, frame(source) labels(longlabel) keep("`wanted'") drop("`removed'") nodraw
    assert r(k) == 1
    tempname tab
    matrix `tab' = r(table)
    assert `tab'[1,1] == 4
}
if !_rc local ++pass

**# noci hides prediction intervals and excludes them from axis limits
local ++tests
capture noisily {
    eplot estimate ll ul, pi(pl ph) nodraw
    assert strpos(`"`r(cmd)'"', "lpattern(dash)") > 0
    eplot estimate ll ul, pi(pl ph) noci nodraw
    assert strpos(`"`r(cmd)'"', "rspike") == 0
    assert strpos(`"`r(cmd)'"', "scatter") > 0
}
if !_rc local ++pass

local ++tests
capture noisily {
    eplot, frame(source) pi(pl ph) noci logscale vertical nodraw
    assert r(k) == 2
    assert strpos(`"`r(cmd)'"', "rspike") == 0
}
if !_rc local ++pass

local fail = `tests' - `pass'
_eplot_qa_result test_eplot_data_review, tests(`tests') pass(`pass') fail(`fail')
if `fail' exit 9
