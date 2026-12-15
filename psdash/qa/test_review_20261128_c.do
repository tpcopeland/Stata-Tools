* test_review_20261128_c.do -- review 2026-11-28 slice C (overlap, combined, graphs)
* Author: Timothy P Copeland, Karolinska Institutet
*
*   C1  multi-group graphoptions() is accepted (overlap, compact, support)
*   C2  detailed multi-group legend keys follow a scheme() in graphoptions()
*   C3  r(min_ps_*)/r(max_ps_*) equal the data values exactly
*   C4  combined report() into an existing workbook drops stale panel sheets
*
* Usage: cd psdash/qa && stata-mp -b do test_review_20261128_c.do
version 16.0
capture log close _all
log using test_review_20261128_c.log, replace nomsg
do "`c(pwd)'/_psdash_bootstrap.do"
local tests = 0
local pass = 0
local fail = 0
local skip = 0
global RV28C_FAILED ""

capture program drop _rv28c_rec
program define _rv28c_rec
    args name rc
    if `rc' {
        display as error "FAIL: `name' (rc=`rc')"
        global RV28C_FAILED "$RV28C_FAILED `name'"
    }
    else display as result "PASS: `name'"
end

capture program drop _rv28c_mg
program define _rv28c_mg
    clear
    set seed 1
    set obs 600
    generate double x1 = rnormal()
    generate double x2 = rnormal()
    generate byte arm = 1 + (runiform() < .33) + (runiform() < .33)
    quietly mlogit arm x1 x2
    quietly predict double p1 p2 p3, pr
end

**# C1: multi-group graphoptions() in overlap (detailed, compact) and support
capture noisily {
    _rv28c_mg
    graph drop _all
    capture noisily psdash overlap arm, psvars(p1 p2 p3) graphoptions(xlabel(0(.25)1))
    assert _rc == 0
    assert r(K) == 3 & r(N) == 600
    graph drop _all
    capture noisily psdash overlap arm, psvars(p1 p2 p3) compact graphoptions(ylabel(0(.5)1))
    assert _rc == 0
    assert r(K) == 3 & r(N) == 600
    graph drop _all
    capture noisily psdash support arm, psvars(p1 p2 p3) graphoptions(note(x))
    assert _rc == 0
    assert r(K) == 3 & r(N) == 600
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_rv28c_rec "C1: multigroup graphoptions accepted" `rc'

**# C2: legend key colours match panel line colours under graphoptions(scheme())
local _rv28c_scheme "`c(scheme)'"
capture noisily {
    _rv28c_mg
    graph drop _all
    set scheme s2color
    generate byte s = 1
    _psdash_mgps_graph, treatment(arm) samplevar(s) psvars(p1 p2 p3) ///
        levels(1 2 3) name(gm) gpsfloor(0.01) graphoptions(scheme(s1mono))
    forvalues j = 1/3 {
        local pan "`.gm.graphs[1].graphs[1].plotregion1.plot`j'.style.line.color.setting'"
        local leg "`.gm.graphs[2].plotregion1.plot`j'.style.line.color.setting'"
        assert "`pan'" != "" & "`leg'" != ""
        display "series `j': panel=[`pan'] legend=[`leg']"
        assert "`pan'" == "`leg'"
    }
}
local rc = _rc
set scheme `_rv28c_scheme'
local ++tests
if `rc' local ++fail
else local ++pass
_rv28c_rec "C2: legend keys follow graphoptions scheme" `rc'

**# C3: r(min_ps_*) / r(max_ps_*) are bit-exact data values
capture noisily {
    local found 0
    local it 0
    while !`found' & `it' < 400 {
        local ++it
        clear
        set seed `it'
        set obs 400
        generate double x = rnormal()
        generate byte t = runiform() < invlogit(x)
        generate double ps = invlogit(.8*x + .01*rnormal())
        foreach g in 0 1 {
            quietly summarize ps if t == `g'
            local mn`g' = r(min)
            scalar smn`g' = r(min)
            local mx`g' = r(max)
            scalar smx`g' = r(max)
            if `mn`g'' != smn`g' | `mx`g'' != smx`g' local found 1
        }
    }
    assert `found'
    display "drift dataset seed `it'"
    quietly psdash overlap t ps, nograph
    display "min_ctrl psdash " %21x r(min_ps_control) " data " %21x smn0 " min_trt psdash " %21x r(min_ps_treated) " data " %21x smn1
    assert !missing(r(min_ps_control)) & r(min_ps_control) == smn0
    assert !missing(r(min_ps_treated)) & r(min_ps_treated) == smn1
    assert !missing(r(max_ps_control)) & r(max_ps_control) == smx0
    assert !missing(r(max_ps_treated)) & r(max_ps_treated) == smx1
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_rv28c_rec "C3: r(min/max_ps) exact" `rc'

**# C4: report() into an existing workbook leaves no stale panel sheets
tempfile rep
local repf "`rep'.xlsx"
capture noisily {
    clear
    set seed 7
    set obs 500
    generate double x = rnormal()
    generate double z = rnormal()
    generate byte t = runiform() < invlogit(x)
    quietly logit t x z
    quietly predict double ps, pr
    capture erase "`repf'"
    quietly psdash combined t ps, covariates(x z) report("`repf'")
    replace ps = invlogit(2*x)
    quietly psdash combined t ps, nobalance noweights report("`repf'")
    quietly import excel using "`repf'", describe
    local nws = r(N_worksheet)
    local names ""
    forvalues i = 1/`nws' {
        local names "`names' `r(worksheet_`i')'"
    }
    display "sheets after run 2:`names'"
    assert strpos("`names'", "Balance") == 0
    assert strpos("`names'", "Weights") == 0
    assert strpos("`names'", "Summary") > 0
}
local rc = _rc
capture erase "`repf'"
local ++tests
if `rc' local ++fail
else local ++pass
_rv28c_rec "C4: report() no stale panel sheets" `rc'

graph drop _all
display "RESULT: test_review_20261128_c tests=`tests' pass=`pass' fail=`fail' skip=`skip'"
if `fail' display as error "Failed:$RV28C_FAILED"
global RV28C_FAILED
_psdash_qa_cleanup
log close
if `fail' {
    exit 1
}
