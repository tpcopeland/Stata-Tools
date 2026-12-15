*! test_review_combined.do  2026/12/14
*! Dashboard sample, scorecard, caller data and workbook rollback
*! Author: Timothy P Copeland, Karolinska Institutet

version 16.0
clear all
set varabbrev off
capture log close _all
log using test_review_combined.log, replace nomsg
do "`c(pwd)'/_psdash_bootstrap.do"
discard

program define _rcmb_data
    clear
    set obs 100
    generate byte tr = _n > 50
    generate double x = mod(_n - 1, 50)
    generate double ps = .25 + x / 100
    generate double w = 1
end

local tests 0
local fail 0
foreach panel in weights balance {
    capture noisily {
        _rcmb_data
        replace w = .a in 1
        replace ps = . in 51
        local opts "nobalance"
        if "`panel'" == "balance" local opts "noweights covariates(x)"
        quietly psdash combined tr ps, wvar(w) nooverlap nosupport `opts'
        assert r(N_analysis) == 98 & r(n_wt_dropped) == 2
        assert "`r(verdict)'" == "FAIL" & r(n_warnings) == 2
        assert "`r(warning_panels)'" == "`panel'"
        assert strpos(`"`r(warnings)'"', "[`panel'] 1 obs dropped (missing weight)") > 0
        assert strpos(`"`r(warnings)'"', "[`panel'] 1 obs dropped (missing PS)") > 0
        quietly graph describe psdash_c_summary
        local card `"`r(command)'"'
        assert strpos(`"`card'"', "Flag") > 0
        assert strpos(`"`card'"', "missing weight") > 0
        assert strpos(`"`card'"', "missing PS") > 0
    }
    local rc = _rc
    local ++tests
    if `rc' local ++fail
    display cond(`rc', "FAIL: ", "PASS: ") "`panel' row agrees with findings"
}

capture noisily {
    _rcmb_data
    quietly psdash combined tr ps, nobalance noweights nosupport
    assert r(longitudinal) == 0 & r(N_analysis) == 100
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "cross-sectional route flag"

capture noisily {
    _rcmb_data
    forvalues i = 0/9 {
        generate double __00000`i'_mine = 100 * `i' + _n
    }
    capture psdash_combined tr ps, nobalance noweights nosupport
    local collision = _rc
    assert `collision' == 110 & _N == 100
    forvalues i = 0/9 {
        assert __00000`i'_mine == 100 * `i' + _n
    }
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "caller columns survive panel cleanup"

capture noisily {
    clear
    set obs 90
    generate byte arm = mod(_n,3)
    generate double a = 1/6
    generate double b = .3
    generate double c = 1 - a - b
    quietly psdash combined arm, psvars(a b c) gpsfloor(.16666666666666666) ///
        nobalance noweights nooverlap
    assert r(n_gps_violate) == 0 & "`r(verdict)'" == "PASS"
    quietly psdash combined arm, psvars(a b c) gpsfloor(.16666666666666669) ///
        nobalance noweights nooverlap
    assert r(n_gps_violate) == 90 & "`r(verdict)'" == "FAIL"
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "GPS equality and adjacent cutoff"

capture noisily {
    clear
    set obs 6
    generate byte tr = _n > 3
    generate double x = 3*mod(_n - 1, 3) + tr
    generate double ps = .5
    quietly psdash combined tr ps, covariates(x) threshold(.33333333333333325) ///
        nooverlap noweights nosupport
    assert r(n_imbalanced) == 1 & "`r(verdict)'" == "FAIL"
    assert r(threshold) == .33333333333333325
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "SMD cutoff below one third"

capture noisily {
    _rcmb_data
    generate byte z = tr
    quietly psdash combined tr ps, covariates(z x) threshold(100) ///
        nooverlap noweights nosupport
    assert r(n_imbalanced) == 1 & "`r(verdict)'" == "FAIL"
    quietly graph describe psdash_c_summary
    assert strpos(`"`r(command)'"', "undefined") > 0
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "scorecard identifies undefined SMD"

capture noisily {
    clear
    set obs 6
    generate byte tr = _n > 3
    generate double ps = cond(_n == 1, .1, cond(_n == 6, .8, cond(inlist(_n,2,4), .4, .7)))
    quietly psdash combined tr ps, nobalance noweights nooverlap overlapmax(33.33333333333333)
    assert r(overlapmax) == 33.33333333333333
    assert r(pct_outside) == 100 / 3 & "`r(verdict)'" == "FAIL"
    local exact : display %21x (100/3)
    quietly psdash combined tr ps, nobalance noweights nooverlap overlapmax(`exact')
    assert r(pct_outside) == r(overlapmax) & "`r(verdict)'" == "PASS"
    quietly psdash overlap tr ps, nograph
    assert r(pct_outside) == 100 / 3
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "overlap cutoff below one third"

capture noisily {
    _rcmb_data
    quietly psdash combined tr ps, nobalance nooverlap nosupport wvar(w) essmin(99.99999999999999)
    assert r(essmin) == 99.99999999999999
    assert r(ess_pct) == 100 & "`r(verdict)'" == "PASS"
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "ESS cutoff preserves all supplied digits"

capture noisily {
    _rcmb_data
    keep if inlist(_n,1,2,3,51,52,53)
    replace w = 2 in 6
    quietly psdash combined tr ps, nobalance nooverlap nosupport wvar(w) essmin(90.74074074074075)
    assert r(ess_pct) == 4900/54 & r(ess_pct) == r(essmin)
    assert "`r(verdict)'" == "PASS"
    quietly psdash combined tr ps, nobalance nooverlap nosupport wvar(w) essmin(90.74074074074076)
    assert "`r(verdict)'" == "FAIL" & r(n_warnings) == 1
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "ESS percentage at and below the cutoff"

capture noisily {
    clear
    set obs 18
    generate byte tr = mod(_n,2)
    generate double ps = .25 + _n / 40
    generate double w = 1 + 3*(_n == 18)
    quietly psdash combined tr ps, nobalance nooverlap nosupport wvar(w) essmin(74.24242424242425)
    assert r(ess_pct) == 44100/594 & r(ess_pct) == r(essmin)
    assert "`r(verdict)'" == "PASS"
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "ESS percentage at an exact noninteger threshold"

capture noisily {
    clear
    set obs 68
    generate byte tr = mod(_n,2)
    generate double ps = .25 + _n / 140
    generate double w = 1 + 7*(_n == 68)
    local target : display %21x (562500/8908)
    quietly psdash combined tr ps, nobalance nooverlap nosupport wvar(w) essmin(`target')
    assert r(ess_pct) == 562500/8908 & r(ess_pct) == r(essmin)
    assert "`r(verdict)'" == "PASS"
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "ESS percentage compares at full precision"

tempfile base
local book "`base'.xlsx"
capture noisily {
    _rcmb_data
    replace w = -1 in 1
    capture psdash combined tr ps, nobalance wvar(w) report("`book'")
    local badrc = _rc
    assert `badrc' == 198
    assert !fileexists("`book'")
}
local rc = _rc
capture erase "`book'"
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "later panel failure leaves no partial workbook"

capture noisily {
    _rcmb_data
    quietly putexcel set "`book'", sheet(Original) replace
    quietly putexcel A1 = "keep this"
    putexcel clear
    capture psdash combined tr ps, nobalance noweights nosupport ///
        report("`book'") saving("`base'/missing.png")
    local badrc = _rc
    assert `badrc' != 0 & r(N_analysis) == 100
    assert `"`r(report)'"' == ""
    quietly import excel using "`book'", sheet(Original) clear
    assert _N == 1 & A[1] == "keep this"
}
local rc = _rc
capture erase "`book'"
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "graph error cannot advertise a rolled-back report"

capture graph drop _all
_psdash_qa_cleanup
local pass = `tests' - `fail'
display "RESULT: test_review_combined tests=`tests' pass=`pass' fail=`fail'"
log close
if `fail' exit 1
