* test_cycle_20261130_outtab.do - 2026-11-30 review cycle, outtab
* F1 the CI heading carries the level the fits used: level( 90 ), level (90),
*    level(90 ), l(90) and set level all label 90%, never the 95% default
* F4 a model with a time-series operator (L.x, D.x, L2.x) is fitted on its
*    complete-case sample: N_cc counts the rows where L.x exists, so the
*    ratio prints instead of droptext()
* R1 multilevel option text (|| id:) keeps an unfitted heading, and a fitted
*    mixed dfmethod(kroger) t interval labels its own level
* Controls: compact level(90), the default 95%, a plain lagged variable,
*    and logit perfect prediction still printing droptext() (-2)

clear all
set more off
set varabbrev off
version 17.0

capture log close _cyc_ot
log using "test_cycle_20261130_outtab.log", replace text name(_cyc_ot)

local qa_dir "`c(pwd)'"
local pkg_dir = regexr("`qa_dir'", "/qa$", "")
local output_dir "`qa_dir'/output"
if "$TABTOOLS_QA_OUTPUT_DIR" != "" local output_dir "$TABTOOLS_QA_OUTPUT_DIR"
capture mkdir "`output_dir'"

capture ado uninstall tabtools
quietly net install tabtools, from("`pkg_dir'") replace

local test_count = 0
local pass_count = 0
local fail_count = 0

capture program drop _cot_data
program define _cot_data
    clear
    set obs 80
    generate t = _n
    tsset t
    generate byte arm = _n > 40
    generate byte y = mod(_n, 4) == 0 | (arm & mod(_n, 4) == 1)
    generate x = mod(_n, 7)
    generate lag_x = L.x
    generate byte g = mod(_n, 3)
end

* stores the native estimate and limits of the last fit (r(table), column arm)
capture program drop _cot_grab
program define _cot_grab
    matrix _cotN = r(table)
    local j = colnumb(_cotN, "arm")
    scalar cot_b = _cotN[1, `j']
    scalar cot_ll = _cotN[rownumb(_cotN, "ll"), `j']
    scalar cot_ul = _cotN[rownumb(_cotN, "ul"), `j']
    scalar cot_crit = _cotN[rownumb(_cotN, "crit"), `j']
    scalar cot_df = _cotN[rownumb(_cotN, "df"), `j']
end

* asserts outtab's r(table) row 1, model k, equals the native fit from _cot_grab
capture program drop _cot_same
program define _cot_same
    args k
    matrix _cotT = r(table)
    local jb = colnumb(_cotT, "b`k'")
    local jl = colnumb(_cotT, "lb`k'")
    local ju = colnumb(_cotT, "ub`k'")
    assert !missing(_cotT[1, `jb']) & !missing(_cotT[1, `jl']) & !missing(_cotT[1, `ju'])
    assert !missing(cot_b) & !missing(cot_ll) & !missing(cot_ul)
    assert !missing(_cotT[1, `jb'], cot_b) & reldif(_cotT[1, `jb'], cot_b) < 1e-10
    assert !missing(_cotT[1, `jl'], cot_ll) & reldif(_cotT[1, `jl'], cot_ll) < 1e-10
    assert !missing(_cotT[1, `ju'], cot_ul) & reldif(_cotT[1, `ju'], cot_ul) < 1e-10
end

**# F1: a padded or spaced level() labels the level the fit used
capture noisily {
    _cot_data
    set level 95
    local i 0
    foreach o in "irr vce(robust) level( 90 )" "irr level (90)" "irr level(90 )" "irr vce(robust) l(90)" {
        local ++i
        * native: the limits and the level the estimator printed
        quietly poisson y arm, `o'
        _cot_grab
        * the native fit used 90%
        assert !missing(cot_crit) & abs(cot_crit - invnormal(.95)) < 1e-12
        local csv "`output_dir'/cyc_ot_f1_`i'.csv"
        capture erase "`csv'"
        outtab y, exposure(arm) estimator(poisson, `o') frame(_cot1, replace) csv("`csv'")
        _cot_same 1
        frame _cot1: local _lab3 : variable label c3
        assert `"`_lab3'"' == "Crude, RR (90% CI)"
        * the CSV carries the same heading and never the 95% one
        mata: st_local("_hd", strofreal(sum(strpos(cat(st_local("csv")), "Crude, RR (90% CI)") :> 0)))
        mata: st_local("_h95", strofreal(sum(strpos(cat(st_local("csv")), "95% CI") :> 0)))
        assert `_hd' == 1 & `_h95' == 0
    }
    frame drop _cot1
}
if _rc == 0 {
    display as result "  PASS: F1 level( 90 ), level (90), level(90 ), l(90): native 90% limits under a 90% heading"
    local ++pass_count
}
else {
    display as error "  FAIL: F1 padded or spaced level() heading (rc=`=_rc')"
    local ++fail_count
}

**# F1b: set level and a t interval (regress, level(80)) label their own level
capture noisily {
    _cot_data
    set level 90
    quietly poisson y arm, irr
    _cot_grab
    outtab y, exposure(arm) estimator(poisson, irr) frame(_cot1b, replace)
    _cot_same 1
    frame _cot1b: local _lab3 : variable label c3
    assert `"`_lab3'"' == "Crude, RR (90% CI)"
    set level 95
    quietly regress y arm, level( 80 )
    _cot_grab
    assert !missing(cot_df, cot_crit) & abs(cot_crit - invttail(cot_df, .10)) < 1e-10
    outtab y, exposure(arm) estimator(regress, level( 80 )) ratiolabel(RD) format(%9.6f) frame(_cot1b, replace)
    _cot_same 1
    frame _cot1b: local _lab3 : variable label c3
    assert `"`_lab3'"' == "Crude, RD (80% CI)"
    frame drop _cot1b
}
local _rc1b = _rc
set level 95
if `_rc1b' == 0 {
    display as result "  PASS: F1b set level 90 and a t-based level( 80 ) label the fit's level"
    local ++pass_count
}
else {
    display as error "  FAIL: F1b set level / t interval heading (rc=`_rc1b')"
    local ++fail_count
}

**# F1c: no model fitted (minevents): the option's level as Stata parses it;
* a level() that does not parse and no fitted table is refused
capture noisily {
    _cot_data
    outtab y, exposure(arm) estimator(poisson, irr level( 90 )) minevents(1000) frame(_cot1c, replace)
    frame _cot1c: local _lab3 : variable label c3
    assert `"`_lab3'"' == "Crude, RR (90% CI)"
    frame _cot1c: assert c3[1] == "–"
    capture noisily outtab y, exposure(arm) estimator(poisson, irr level(150)) frame(_cot1c2)
    assert _rc == 198
    capture confirm frame _cot1c2
    assert _rc == 111
    * two equations giving different level() values and no fitted table
    generate id = ceil(t / 4)
    capture noisily outtab y, exposure(arm) estimator(mepoisson, level(90) || id:, irr level(80)) minevents(1000) frame(_cot1c3)
    assert _rc == 198
    capture confirm frame _cot1c3
    assert _rc == 111
    frame drop _cot1c
}
if _rc == 0 {
    display as result "  PASS: F1c unfitted heading from the parsed level(); an unparseable level() is refused"
    local ++pass_count
}
else {
    display as error "  FAIL: F1c unfitted level heading (rc=`=_rc')"
    local ++fail_count
}

**# R1: multilevel option text ("|| id: [, re-options]", as in mepoisson,
* melogit, mixed) gives the heading level with no model fitted, from either
* equation's level(), and a fitted mixed t interval (dfmethod(kroger)) labels
* its own level with the native limits
capture noisily {
    _cot_data
    generate id = ceil(t / 4)
    set level 95
    local i 0
    foreach e in "mepoisson, || id:, irr level(90)" "mepoisson, || id:, irr" "melogit, level(80) || id:, or" "mixed, || id:, level(99) dfmethod(kroger)" "mixed, || id:" {
        local ++i
        local want : word `i' of 90 95 80 99 95
        outtab y, exposure(arm) estimator(`e') minevents(1000) frame(_cotr1, replace)
        frame _cotr1: local _lab3 : variable label c3
        assert strpos(`"`_lab3'"', "(`want'% CI)") > 0
        frame _cotr1: assert c3[1] == "–"
    }
    quietly mixed y arm || id:, reml dfmethod(kroger) level(80)
    _cot_grab
    assert !missing(cot_df, cot_crit) & abs(cot_crit - invttail(cot_df, .10)) < 1e-10
    outtab y, exposure(arm) estimator(mixed, || id:, reml dfmethod(kroger) level(80)) ratiolabel(RD) frame(_cotr1, replace)
    _cot_same 1
    frame _cotr1: local _lab3 : variable label c3
    assert `"`_lab3'"' == "Crude, RD (80% CI)"
    frame drop _cotr1
}
local _rcr1 = _rc
set level 95
if `_rcr1' == 0 {
    display as result "  PASS: R1 || id: option text: unfitted headings from either equation's level(); fitted kroger t interval"
    local ++pass_count
}
else {
    display as error "  FAIL: R1 multilevel option text heading (rc=`_rcr1')"
    local ++fail_count
}

**# C1 control: compact level(90) and the default stay as they were
capture noisily {
    _cot_data
    quietly poisson y arm, irr vce(robust) level(90)
    _cot_grab
    outtab y, exposure(arm) estimator(poisson, irr vce(robust) level(90)) frame(_cotc1, replace)
    _cot_same 1
    frame _cotc1: local _lab3 : variable label c3
    assert `"`_lab3'"' == "Crude, RR (90% CI)"
    quietly poisson y arm, irr vce(robust)
    _cot_grab
    outtab y, exposure(arm) frame(_cotc1, replace)
    _cot_same 1
    frame _cotc1: local _lab3 : variable label c3
    assert `"`_lab3'"' == "Crude, RR (95% CI)"
    frame drop _cotc1
}
if _rc == 0 {
    display as result "  PASS: C1 compact level(90) and the default 95% heading unchanged"
    local ++pass_count
}
else {
    display as error "  FAIL: C1 level control (rc=`=_rc')"
    local ++fail_count
}

**# F4: a time-series operator in models() is fitted on its own complete cases
capture noisily {
    _cot_data
    local k0 = c(k)
    foreach spec in "L.x" "D.x" "L2.x" "i.g L.x" "c.x#c.L.x" "i.g#cL.x" {
        quietly poisson y arm `spec', irr vce(robust)
        local nN = e(N)
        _cot_grab
        local want = strtrim(string(cot_b, "%4.2f"))
        outtab y, exposure(arm) models("`spec'") frame(_cot4, replace)
        matrix F = r(fits)
        _cot_same 1
        assert F[1, colnumb(F, "rc")] == 0
        assert F[1, colnumb(F, "N")] == `nN' & F[1, colnumb(F, "N_cc")] == `nN'
        frame _cot4: assert strpos(c3[1], "`want' (") == 1
        frame _cot4: assert c3[1] != "not estimable (sample reduced)"
        * the operator terms are temporary: no variable is left behind
        assert c(k) == `k0'
    }
    frame drop _cot4
}
if _rc == 0 {
    display as result "  PASS: F4 L.x, D.x, L2.x, i.g L.x, L.x in interactions: native estimate, N_cc = e(N), no droptext"
    local ++pass_count
}
else {
    display as error "  FAIL: F4 time-series operator complete-case sample (rc=`=_rc')"
    local ++fail_count
}

**# C2 control: a plain lagged variable, and logit perfect prediction still -2
capture noisily {
    _cot_data
    quietly poisson y arm lag_x, irr vce(robust)
    _cot_grab
    local nN = e(N)
    outtab y, exposure(arm) models("lag_x") frame(_cotc2, replace)
    matrix F = r(fits)
    _cot_same 1
    assert F[1, 3] == `nN' & F[1, 4] == `nN' & F[1, 8] == 0
    frame _cotc2: assert c3[1] == "1.95 (1.05, 3.63)"
    * c predicts failure perfectly: logit drops the c == 1 rows
    generate byte c = mod(_n, 2)
    generate byte y2 = y & c == 0
    quietly count
    local nall = r(N)
    quietly logit y2 arm c
    assert e(N) < `nall'
    outtab y2, exposure(arm) models("" \ "c") estimator(logit, or) frame(_cotc2, replace)
    matrix T = r(table)
    assert T[1, 12] == -2 & missing(T[1, 9])
    frame _cotc2: assert c4[1] == "not estimable (sample reduced)"
    frame drop _cotc2
}
if _rc == 0 {
    display as result "  PASS: C2 lag_x unchanged; estimator-side drops still print droptext()"
    local ++pass_count
}
else {
    display as error "  FAIL: C2 complete-case controls (rc=`=_rc')"
    local ++fail_count
}

capture frame drop _cot1
capture frame drop _cot1b
capture frame drop _cot1c
capture frame drop _cot4
capture frame drop _cotc1
capture frame drop _cotc2
set level 95
set varabbrev off

display as result "test_cycle_20261130_outtab QA summary: `pass_count' passed, `fail_count' failed"
local _tc = `pass_count' + `fail_count'
display "RESULT: test_cycle_20261130_outtab tests=`_tc' pass=`pass_count' fail=`fail_count'"
if `fail_count' > 0 exit 1

log close _cyc_ot
