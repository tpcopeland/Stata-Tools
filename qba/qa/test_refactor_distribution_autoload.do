* test_refactor_distribution_autoload.do -- private loader autoload contract
* Package: qba

clear all
version 16.0

capture do "_qba_qa_common.do"
if _rc {
    do "qa/_qba_qa_common.do"
}

_qba_qa_bootstrap, isolated
local orig_plus `"`r(orig_plus)'"'
local orig_personal `"`r(orig_personal)'"'
local plusdir `"`r(plusdir)'"'
local personaldir `"`r(personaldir)'"'

capture noisily {
    discard
    which _qba_require_distributions
    _qba_require_distributions
    program list _qba_parse_dist
    program list _qba_draw_one
    _qba_parse_dist, dist("trapezoidal .7 .8 .9 1")
    assert "`r(dtype)'" == "trapezoidal"
    assert "`r(params)'" == ".7 .8 .9 1"
    set seed 123
    clear
    set obs 5
    _qba_draw_checked, dist("constant .85") gen(_se) n(5) ///
        invalid(_bad) lower(0) upper(1) loweropen
    assert _bad[1] == 0
    assert _se == .85 in 5

    * A partial bundle must be repaired even for a direct internal draw.
    program drop _qba_parse_dist
    _qba_draw_checked, dist("constant .9") gen(_sp) n(5) invalid(_bad)
    assert _sp == .9 & !_bad

    * A stale helper can succeed while returning the wrong distribution.
    program drop _qba_draw_one
    program define _qba_draw_one
        version 16.0
        syntax, DIst(string) GEN(name) N(integer) [U(varname)]
        quietly generate double `gen' = .5
    end
    quietly qba_selection, a(30) b(30) c(20) d(40) ///
        sela(.5) selb(1) selc(1) seld(1) reps(100) seed(111)
    assert r(corrected) == 4 & r(n_valid) == 100
}
local rc = _rc

_qba_qa_restore_isolation, origplus("`orig_plus'") ///
    origpersonal("`orig_personal'") plusdir("`plusdir'") ///
    personaldir("`personaldir'") uninstall

if `rc' {
    display "RESULT: test_refactor_distribution_autoload tests=1 pass=0 fail=1"
    exit `rc'
}
display as result "test_refactor_distribution_autoload passed"
display "RESULT: test_refactor_distribution_autoload tests=1 pass=1 fail=0"
