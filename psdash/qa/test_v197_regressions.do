*! test_v197_regressions.do  2026/12/17
*! A predicted score with nowvar/wvar/matched after logit; the treatment-group cap
*! Author: Timothy P Copeland, Karolinska Institutet
*
* Fail-on-old (psdash 1.9.6):
*   R-PSD-2  psdash balance ps, nowvar (also wvar(), matched, and psdash
*            weights ps, wvar()) after logit took ps for the treatment and
*            exited r(198) (r(920) on 1.9.5 at N = 100,000), while the same
*            call without the option ran.
*   R-PSD-1  an integer identifier given as the treatment reached levelsof
*            unbounded on every route: r(920) or a very long run, not an
*            early refusal.
version 16.0
capture log close _all
log using test_v197_regressions.log, replace nomsg
do "`c(pwd)'/_psdash_bootstrap.do"
set varabbrev on
local tests 0
local fail 0

capture program drop _v197_data
program define _v197_data
    args n
    clear
    set seed 5
    set obs `n'
    generate byte t = runiform() < .5
    generate double a = rnormal() + .09 * t
    generate double b = rnormal() + .09 * t
    generate double w = 1 + runiform()
    quietly logit t a b
    quietly predict double ps
end

capture program drop _v197_logged
program define _v197_logged
    * Run a command, keep its output in a file and its return code in cmdrc.
    * A wide line keeps each error message on one line of the file.
    gettoken path 0 : 0
    local ls = c(linesize)
    set linesize 255
    quietly log using "`path'", text replace name(v197)
    capture noisily `0'
    local rc = _rc
    quietly log close v197
    set linesize `ls'
    c_local cmdrc `rc'
end

**# R-PSD-2: a predicted score with nowvar, wvar() or matched after logit
* The one-variable call must give the same balance as naming the treatment and
* the fitted covariates. N = 100,000 is the size that failed with r(920).
foreach opt in nowvar noweights "wvar(w)" matched {
    local ++tests
    capture noisily {
        _v197_data 100000
        psdash balance ps, `opt' nograph
        assert "`r(treatment)'" == "t"
        assert "`r(source)'" == "estimation"
        assert r(N) == 100000
        tempname B1 raw1 adj1
        matrix `B1' = r(balance)
        scalar `raw1' = r(max_smd_raw)
        scalar `adj1' = r(max_smd_adj)
        psdash balance t ps, covariates(a b) `opt' nograph
        assert mreldif(`B1', r(balance)) == 0
        assert `raw1' == r(max_smd_raw)
        assert `adj1' == r(max_smd_adj)
        assert rowsof(`B1') == 2
    }
    local rc = _rc
    if `rc' local ++fail
    display cond(`rc', "FAIL: ", "PASS: ") "balance ps, `opt' after logit"
}

* Raw balance is the same with and without nowvar (nowvar only drops weights).
local ++tests
capture noisily {
    _v197_data 100000
    tempname raw1
    psdash balance ps, nowvar nograph
    scalar `raw1' = r(max_smd_raw)
    psdash balance ps, nograph
    assert `raw1' == r(max_smd_raw)
    assert "`r(treatment)'" == "t"
}
local rc = _rc
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "raw balance equal with and without nowvar"

local ++tests
capture noisily {
    _v197_data 100000
    psdash weights ps, wvar(w) nograph
    assert "`r(treatment)'" == "t"
    tempname ess1 cv1
    scalar `ess1' = r(ess)
    scalar `cv1' = r(cv)
    psdash weights t ps, wvar(w) nograph
    assert `ess1' == r(ess)
    assert `cv1' == r(cv)
}
local rc = _rc
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "weights ps, wvar() after logit"

* Unchanged: the fitted treatment alone is still a treatment-only call, and an
* integer 0/1 variable that is not the fitted outcome is still a treatment.
local ++tests
capture noisily {
    _v197_data 2000
    psdash balance t, nowvar covariates(a b) nograph
    assert "`r(treatment)'" == "t"
    assert "`r(source)'" == "manual"
    generate byte t2 = 1 - t
    psdash balance t2, wvar(w) covariates(a b) nograph
    assert "`r(treatment)'" == "t2"
    assert "`r(source)'" == "manual"
}
local rc = _rc
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "treatment-only calls unchanged after logit"

**# R-PSD-1: a treatment with more than 100 distinct values is refused early
* An integer identifier has one level per row. Each route must stop with
* r(134) and name the cap, never r(920).
capture program drop _v197_idcase
program define _v197_idcase
    args case
    clear
    set seed 7
    set obs 100000
    generate long pid = _n - 1
    generate double a = rnormal()
    generate double u = runiform()
    generate double w = 1
    generate byte t = mod(_n, 2)
    if "`case'" == "balance_wvar" local cmd "psdash balance pid, wvar(w) covariates(a) nograph"
    else if "`case'" == "balance_nowvar" local cmd "psdash balance pid, nowvar covariates(a) nograph"
    else if "`case'" == "weights_wvar" local cmd "psdash weights pid, wvar(w) nograph"
    else if "`case'" == "manual" local cmd "psdash balance pid u, covariates(a) nograph"
    else if "`case'" == "overlap" local cmd "psdash overlap pid u, nograph"
    else if "`case'" == "detect" local cmd "psdash detect pid u"
    else if "`case'" == "logit" {
        * logit reads every nonzero outcome as 1, so it fits an identifier
        quietly logit pid a
        quietly predict double ps
        local cmd "psdash overlap ps, nograph"
    }
    c_local cmd `"`cmd'"'
end

foreach case in balance_wvar balance_nowvar weights_wvar manual overlap detect logit {
    local ++tests
    capture noisily {
        _v197_idcase `case'
        tempfile out
        _v197_logged "`out'" `cmd'
        assert `cmdrc' == 134
        local text = fileread("`out'")
        assert strpos(`"`macval(text)'"', "treatment pid has 100,000 distinct levels") > 0
        assert strpos(`"`macval(text)'"', "at most 100 treatment groups") > 0
    }
    local rc = _rc
    if `rc' local ++fail
    display cond(`rc', "FAIL: ", "PASS: ") "identifier treatment refused, `case'"
}

* The cap counts the analysis sample: an if restriction to 100 levels runs,
* 101 levels in range are refused, and 100 levels spread over a wide range run.
local ++tests
capture noisily {
    clear
    set seed 11
    set obs 20200
    generate long g = mod(_n, 101)
    generate double a = rnormal()
    generate double w = 1
    psdash balance g if g < 100, wvar(w) covariates(a) nograph
    assert r(K) == 100
    capture psdash balance g, wvar(w) covariates(a) nograph
    assert _rc == 134
    replace g = 1000 * g
    psdash balance g if g < 100000, wvar(w) covariates(a) nograph
    assert r(K) == 100
    capture psdash balance g, wvar(w) covariates(a) nograph
    assert _rc == 134
}
local rc = _rc
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "group cap at the 100/101 boundary"

_psdash_qa_cleanup
capture program drop _v197_data
capture program drop _v197_logged
capture program drop _v197_idcase
local pass = `tests' - `fail'
display "RESULT: test_v197_regressions tests=`tests' pass=`pass' fail=`fail'"
log close
if `fail' exit 1
