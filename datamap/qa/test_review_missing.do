*! test_review_missing.do  2026/12/16
*! datamvp pattern ranks, masking, overlapping variable lists and path aliases
*! Author: Timothy P Copeland, Karolinska Institutet
version 16.0
clear all
set more off
capture log close _all
log using "test_review_missing.log", replace text
do _datamap_qa_install.do "`2'"
do _qa_state.do
do _qa_parity.do
local tests 0
local pass 0
local fail 0

**# Overlapping variable selections count each cell once

foreach mode in numeric mixed {
    local ++tests
    capture noisily {
        clear
        quietly set obs 8
        generate double x = cond(mod(_n, 2), .a, 3)
        if "`mode'" == "numeric" generate double y = cond(_n <= 2, .z, 1)
        else generate str1 y = cond(_n <= 2, "", "x")
        quietly datamvp x x-y y, generate(m)
        assert r(N_vars) == 2 & r(N_mv_total) == 6 & "`r(varlist)'" == "x y"
        assert m_nmiss == mod(_n, 2) + (_n <= 2)
        assert m_pattern == cond(mod(_n, 2), ".", "+") + cond(_n <= 2, ".", "+")
        unab indicators : m_*
        assert "`indicators'" == "m_x m_y m_pattern m_nmiss"
    }
    if _rc {
        local ++fail
        display as error "FAIL: overlapping `mode' selections"
    }
    else local ++pass
}

**# The table and graph must identify the same top pattern at a tie

foreach panel in plain faceted {
    local ++tests
    capture noisily {
        clear
        quietly set obs 20
        generate double arm = _n > 10
        generate double x = cond(mod(_n, 2), .a, 1)
        local opts
        if "`panel'" == "faceted" local opts gby(arm)
        foreach direction in descending ascending {
            local order
            local first "+"
            if "`direction'" == "ascending" {
                local order ascending
                local first "."
            }
            quietly datamvp x, graph(patterns) `opts' top(1) `order' nodraw save(mvp_tie)
            assert r(N_patterns_pooled) == 1 & r(N_patterns) == 2
            frame mvp_tie: assert _N == 2 & pattern[1] == "`first'"
            qa_surface_parity, expect(10) frame(mvp_tie freq 1)
            if "`panel'" == "plain" {
                assert `"`.Graph.note.text[1]'"' == "P1=`first'"
            }
            else {
                forvalues k = 1/2 {
                    assert `"`.Graph.graphs[`k'].note.text[1]'"' == "P1=`first'"
                }
            }
        }
    }
    if _rc {
        local ++fail
        display as error "FAIL: `panel' tie at top(1)"
    }
    else local ++pass
    capture frame drop mvp_tie
}

**# Graph suppression matters even when all overall counts are publishable

foreach route in "graph(bar) gby(arm)" "graph(bar) over(arm)" "graph(patterns) gby(arm)" {
    local ++tests
    capture noisily {
        clear
        quietly set obs 20
        generate double arm = _n > 10
        generate double x = cond(inrange(_n, 2, 11), ., 1)
        quietly datamvp x, safe
        assert r(masked) == 0 & r(N_incomplete) == 10
        quietly datamvp x, safe `route' nodraw
        assert r(masked) == 1 & r(N_patterns_pooled) == 0 & r(N_incomplete) == 10
        quietly replace x = cond(mod(_n, 2), ., 1)
        quietly datamvp x, safe `route' nodraw
        assert r(masked) == 0 & r(N_incomplete) == 10
    }
    if _rc {
        local ++fail
        display as error "FAIL: suppressed group `route'"
    }
    else local ++pass
}

**# Filtering out the rare pattern can leave an ungrouped bar as the only mask

foreach kind in plain stacked {
    local ++tests
    capture noisily {
        clear
        quietly set obs 20
        generate double x = cond(_n == 1, .a, 1)
        local opts
        if "`kind'" == "stacked" local opts stacked
        quietly datamvp x, safe maxmissing(0) notable nosummary
        assert r(masked) == 0 & r(N_patterns) == 1
        quietly datamvp x, safe maxmissing(0) notable nosummary graph(bar) `opts' nodraw
        assert r(masked) == 1 & r(N_patterns_pooled) == 0 & r(N_incomplete) == 1
    }
    if _rc {
        local ++fail
        display as error "FAIL: withheld `kind' bar"
    }
    else local ++pass
}

**# Group exclusions can be the only masked count, including the early return

foreach grouping in gby over {
    foreach mode in clean incomplete {
        local ++tests
        capture noisily {
            clear
            quietly set obs 21
            generate double arm = cond(_n == 21, .a, _n > 10)
            generate double x = 1
            if "`mode'" == "incomplete" quietly replace x = . if mod(_n, 2)
            quietly datamvp x, safe graph(bar) `grouping'(arm) nodraw
            assert r(N) == 20 & r(masked) == 1
            assert "`r(`grouping')'" == "arm" & "`r(`grouping'_levels)'" == "0 1"
        }
        if _rc {
            local ++fail
            display as error "FAIL: `mode' `grouping' exclusion count"
        }
        else local ++pass
    }
}

**# The no-missing shortcut still returns the levels it used for selection

foreach grouping in gby over {
    local ++tests
    capture noisily {
        clear
        quietly set obs 8
        generate double arm = _n > 4
        generate double x = _n
        quietly datamvp x, graph(bar) `grouping'(arm) nodraw
        assert r(N) == 8 & r(N_vars) == 0 & r(masked) == 0
        assert "`r(`grouping')'" == "arm" & "`r(`grouping'_levels)'" == "0 1"
    }
    if _rc {
        local ++fail
        display as error "FAIL: clean `grouping' levels"
    }
    else local ++pass
}

**# Explicit negative thresholds must never select a default

foreach opt in top mincell minmissing maxmissing groupgap {
    local ++tests
    capture noisily {
        clear
        quietly set obs 20
        generate double arm = _n > 10
        generate double x = cond(mod(_n, 2), .a, 1)
        local opts
        if "`opt'" == "groupgap" local opts graph(bar) over(arm) nodraw
        qa_state_snapshot, tag(mvp_option)
        foreach bad in -999999999 . .z {
            capture noisily datamvp x, `opt'(`bad') `opts' generate(check)
            local rc = _rc
            assert `rc' == 198 & c(k) == 2
        }
        qa_state_compare, tag(mvp_option)
        quietly datamvp x, mincell(0) minmissing(0) maxmissing(1) top(1)
        assert r(mincell) == 0 & r(N_patterns) == 2 & r(N_patterns_pooled) == 1
    }
    if _rc {
        local ++fail
        display as error "FAIL: invalid `opt' accepted"
    }
    else local ++pass
}

**# Symlinked directory aliases of the dataset and pattern destination

if c(os) != "Windows" {
    foreach route in save gsaving graphoptions collision {
        local ++tests
        tempfile root
        mkdir "`root'"
        capture noisily {
            clear
            quietly set obs 20
            generate double x = cond(_n <= 10, .a, _n)
            mkdir "`root'/real"
            mkdir "`root'/real/sub"
            python: from pathlib import Path
            python: from sfi import Macro
            python: (Path(Macro.getLocal("root"))/"link").symlink_to("real/sub", target_is_directory=True)
            local source "`root'/real/data.dta"
            local other "`root'/real/other.dta"
            local alias "`root'/link/../data.dta"
            quietly save "`source'", replace
            quietly checksum "`source'"
            local before = r(checksum)
            local here "`c(pwd)'"
            local request `"save("`alias'")"'
            if "`route'" == "gsaving" local request `"graph(bar) gsaving("`alias'", replace) nodraw"'
            if "`route'" == "graphoptions" local request `"graph(bar) graphoptions(sav("`alias'", replace)) nodraw"'
            if "`route'" == "collision" local request `"save("`other'") graph(bar) gsaving("`root'/link/../other.dta", replace) nodraw"'
            qa_state_snapshot, tag(mvp_alias)
            capture noisily datamvp x, `request'
            local rc = _rc
            qa_state_compare, tag(mvp_alias)
            quietly checksum "`source'"
            assert r(checksum) == `before' & `rc' == 198
            assert "`c(pwd)'" == "`here'" & !fileexists("`other'")
            quietly datamvp x, save("`root'/link/other.dta")
            preserve
            quietly use "`root'/real/sub/other.dta", clear
            assert _N == 2 & freq == 10
            restore
        }
        if _rc {
            local ++fail
            display as error "FAIL: `route' via directory symlink"
            capture restore
        }
        else local ++pass
        capture python: (Path(Macro.getLocal("root"))/"link").unlink()
        capture erase "`root'/real/sub/other.dta"
        capture erase "`root'/real/other.dta"
        capture erase "`root'/real/data.dta"
        capture rmdir "`root'/real/sub"
        capture rmdir "`root'/real"
        capture rmdir "`root'"
    }
}

local qa_result "RESULT: test_review_missing tests=`tests' pass=`pass' fail=`fail'"
include _qa_result.do
log close
if `fail' exit 1
