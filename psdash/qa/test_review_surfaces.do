*! test_review_surfaces.do  2026/12/14
*! Caller state, restored fits, hostile strings and workbook values
*! Author: Timothy P Copeland, Karolinska Institutet
version 16.0
clear all
capture log close _all
log using test_review_surfaces.log, replace nomsg
do "`c(pwd)'/_psdash_bootstrap.do"
discard
foreach helper in state hostile lifecycle parity {
    quietly do "`qa_dir'/_qa_`helper'.do"
}
local tests 0
local fail 0
program define _surf_data
    clear
    set obs 100
    generate byte t = _n > 50
    generate double x = mod(_n - 1,50)
    generate double ps = .25 + x / 100
    generate double w = 1
    quietly regress x t
    matrix balance = (42, 17)
    scalar ess = -3
    global S_1 "prior one"
    global S_2 "prior two"
    global S_3 "prior three"
    global S_4 "prior four"
    global T_gm_fix_span 1
    char _dta[caller] "original"
end

**# Check both public entry points with active estimates and caller objects
capture noisily {
    _surf_data
    set varabbrev on
    qa_state_snapshot, tag(ok)
    quietly psdash detect t ps
    qa_state_compare, tag(ok)
    assert "`r(treatment)'" == "t"
    set varabbrev off
    qa_state_snapshot, tag(bad)
    capture psdash detect t ps, badoption
    assert _rc == 198
    qa_state_compare, tag(bad)
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "psdash state"

capture noisily {
    _surf_data
    set varabbrev on
    qa_state_snapshot, tag(ok)
    quietly psdash_detect t ps
    qa_state_compare, tag(ok)
    assert "`r(treatment)'" == "t"
    set varabbrev off
    qa_state_snapshot, tag(bad)
    capture psdash_detect t ps, badoption
    assert _rc == 198
    qa_state_compare, tag(bad)
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "psdash_detect state"

capture noisily {
    _surf_data
    set varabbrev on
    qa_state_snapshot, tag(ok)
    quietly psdash_overlap t ps, _panel
    qa_state_compare, tag(ok)
    assert "`r(treatment)'" == "t"
    set varabbrev off
    qa_state_snapshot, tag(bad)
    capture psdash_overlap t ps, _panel badoption
    assert _rc == 198
    qa_state_compare, tag(bad)
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "psdash_overlap state"

capture noisily {
    _surf_data
    set varabbrev on
    qa_state_snapshot, tag(ok)
    quietly psdash_balance t ps, covariates(x) loveplot _panel
    qa_state_compare, tag(ok)
    assert "`r(treatment)'" == "t"
    set varabbrev off
    qa_state_snapshot, tag(bad)
    capture psdash_balance t ps, covariates(x) loveplot _panel badoption
    assert _rc == 198
    qa_state_compare, tag(bad)
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "psdash_balance state"

capture noisily {
    _surf_data
    set varabbrev on
    qa_state_snapshot, tag(ok)
    quietly psdash_weights t ps, wvar(w) graph _panel
    qa_state_compare, tag(ok)
    assert "`r(treatment)'" == "t"
    set varabbrev off
    qa_state_snapshot, tag(bad)
    capture psdash_weights t ps, wvar(w) graph _panel badoption
    assert _rc == 198
    qa_state_compare, tag(bad)
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "psdash_weights state"

capture noisily {
    _surf_data
    set varabbrev on
    qa_state_snapshot, tag(ok)
    quietly psdash_support t ps, _panel
    qa_state_compare, tag(ok)
    assert "`r(treatment)'" == "t"
    set varabbrev off
    qa_state_snapshot, tag(bad)
    capture psdash_support t ps, _panel badoption
    assert _rc == 198
    qa_state_compare, tag(bad)
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "psdash_support state"

capture noisily {
    _surf_data
    set varabbrev on
    qa_state_snapshot, tag(ok)
    quietly psdash_combined t ps, covariates(x) wvar(w)
    qa_state_compare, tag(ok)
    assert "`r(treatment)'" == "t"
    set varabbrev off
    qa_state_snapshot, tag(bad)
    capture psdash_combined t ps, covariates(x) wvar(w) badoption
    assert _rc == 198
    qa_state_compare, tag(bad)
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "psdash_combined state"

capture noisily {
    qa_hostile_missing, clear
    generate byte t = group - 1
    quietly psdash balance t, covariates(x) nowvar
    assert r(n_cov_min) == 6 & r(n_cov_incomplete) == 1
    assert el(r(balance),1,1) == 2 & el(r(balance),1,2) == 2
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "extended missing values by arm"

capture noisily {
    sysuse auto, clear
    * A successful teffects return alone does not establish convergence.
    foreach rhs in mpg turn {
        quietly teffects ipw (price) (foreign `rhs')
        assert e(converged) == 1
    }
    qa_lifecycle, fita(teffects ipw (price) (foreign mpg)) ///
        fitb(teffects ipw (price) (foreign turn)) ///
        post(psdash overlap, nograph; psdash support, nograph; psdash weights; ///
            psdash balance; psdash combined)
    quietly teffects ipw (price) (foreign mpg) if _n <= 70
    quietly psdash support, nograph
    assert r(n_excluded) == 4 & r(n_estimation) == 70
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "restoring the first fit restores panel results"

**# The manual fixture fixes N, both means, and the number of findings
tempfile stub
local file "`stub'.xlsx"
capture noisily {
    _surf_data
    quietly psdash overlap t ps, nograph xlsx("`file'")
    qa_surface_parity, expect(100) result(r(N)) xlsx("`file'" Overlap B5)
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "overlap workbook"

capture erase "`file'"
capture noisily {
    _surf_data
    quietly psdash support t ps, nograph xlsx("`file'")
    qa_surface_parity, expect(100) result(r(N)) xlsx("`file'" Support B5)
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "support workbook"

capture erase "`file'"
capture noisily {
    _surf_data
    quietly psdash weights t ps, wvar(w) xlsx("`file'")
    qa_surface_parity, expect(100) result(r(ess)) xlsx("`file'" Weights B12)
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "weights workbook"

capture erase "`file'"
capture noisily {
    _surf_data
    quietly psdash balance t ps, covariates(x) wvar(w) xlsx("`file'")
    qa_surface_parity, expect(24.5) result(el(r(balance),1,1)) xlsx("`file'" Balance B3)
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "balance workbook"

capture erase "`file'"
capture noisily {
    _surf_data
    quietly psdash combined t ps, covariates(x) wvar(w) report("`file'")
    qa_surface_parity, expect(0) result(r(n_warnings)) xlsx("`file'" Summary B8)
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "combined workbook"

capture erase "`file'"
**# Read the literal title from the panel output, independent of stored results
program define _surf_title
    args key
    mata: st_local("label", st_global(st_local("key")))
    tempfile text
    local opts "nograph"
    if "$SURF_PANEL" == "balance" local opts "covariates(x) nograph"
    if "$SURF_PANEL" == "combined" local opts "nooverlap nosupport nobalance"
    log using "`text'", text replace name(surf)
    capture noisily psdash $SURF_PANEL t ps, `opts' title(`"`macval(label)'"')
    local rc = _rc
    log close surf
    if `rc' exit `rc'
    mata: st_global("SURF_FOUND", any(cat(st_local("text")) :== st_local("label")) ? st_local("label") : "")
end

foreach panel in overlap support balance combined {
    capture noisily {
        _surf_data
        global SURF_PANEL "`panel'"
        qa_hostile_strings, check(_surf_title) result(SURF_FOUND)
        assert r(n) == 9
    }
    local rc = _rc
    local ++tests
    if `rc' local ++fail
    display cond(`rc', "FAIL: ", "PASS: ") "`panel' title corpus"
}
macro drop SURF_PANEL SURF_FOUND
capture noisily {
    _surf_data
    qa_hostile_strings
    local corpus "`r(names)'"
    foreach key of local corpus {
        mata: st_local("label", st_global(st_local("key")))
        capture quietly psdash weights t ps, wvar(w) xlsx("`file'") sheet(`"`macval(label)'"')
        local rc = _rc
        display "worksheet `key' rc=`rc'"
        if inlist("`key'", "QA_HS_TICKPAIR", "QA_HS_DQ", "QA_HS_BSLASH", "QA_HS_APOS", ///
                "QA_HS_TICK", "QA_HS_DOLLAR") {
            assert `rc' == 198 & !fileexists("`file'")
        }
        else {
            assert `rc' == 0
            quietly import excel using "`file'", describe
            assert r(N_worksheet) == 1
            mata: assert(st_global("r(worksheet_1)") == st_local("label"))
            erase "`file'"
        }
    }
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "weights worksheet names"

capture erase "`file'"
capture graph drop _all
macro drop QA_HS_* S_1 S_2 S_3 S_4 T_gm_fix_span
_psdash_qa_cleanup
local pass = `tests' - `fail'
display "RESULT: test_review_surfaces tests=`tests' pass=`pass' fail=`fail'"
log close
if `fail' exit 1
