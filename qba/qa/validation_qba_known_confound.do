* validation_qba_known_confound.do -- known-answer validation for qba_confound
* Package: qba
* Usage: cd qba/qa && stata-mp -b do validation_qba_known_confound.do

clear all
version 16.0

* Bootstrap from package root derived from qa/ working directory.
local qa_dir "`c(pwd)'"
local pkg_dir "`qa_dir'/.."
capture confirm file "`pkg_dir'/qba.pkg"
if _rc {
    local pkg_dir "`qa_dir'"
    capture confirm file "`pkg_dir'/qba.pkg"
    if _rc {
        display as error "could not locate qba package root from `c(pwd)'"
        exit 601
    }
    local qa_dir "`pkg_dir'/qa"
}

capture do "_qba_qa_common.do"
if _rc do "qa/_qba_qa_common.do"
_qba_qa_bootstrap
local qa_restore `"`r(restore)'"'

local test_count = 0
local pass_count = 0
local fail_count = 0

capture program drop _assert_close
program define _assert_close
    args actual expected tolerance
    if "`tolerance'" == "" local tolerance = 1e-10
    if missing(`actual') | missing(`expected') {
        assert missing(`actual') & missing(`expected')
        exit
    }
    local diff = abs(`actual' - `expected')
    if `diff' > `tolerance' {
        display as error "Expected: `expected', Got: `actual' (diff: `diff')"
        exit 9
    }
end

capture program drop _post_onecoef
program define _post_onecoef, eclass
    syntax , CMD(string) B(real) SE(real) [COEF(string) LINK(string)]
    if "`coef'" == "" local coef "x"
    tempname bmat vmat
    matrix `bmat' = (`b')
    matrix colnames `bmat' = `coef'
    matrix `vmat' = (`se' ^ 2)
    matrix rownames `vmat' = `coef'
    matrix colnames `vmat' = `coef'
    ereturn post `bmat' `vmat'
    ereturn local cmd "`cmd'"
    if "`link'" != "" {
        ereturn local link "`link'"
    }
end

**# K1: Schneeweiss rrcd bias factor
local ++test_count
capture noisily {
    * estimate=3, p1=.75, p0=.25, rrcd=5
    * BF = (.75*(5-1)+1)/(.25*(5-1)+1) = 4/2 = 2
    * corrected = 3/2 = 1.5
    qba_confound, estimate(3) measure(RR) p1(.75) p0(.25) rrcd(5)
    _assert_close `=r(observed)' 3 1e-12
    _assert_close `=r(bias_factor)' 2 1e-12
    _assert_close `=r(corrected)' 1.5 1e-12
    _assert_close `=r(ratio)' .5 1e-12
    _assert_close `=r(rrcd)' 5 1e-12
    assert "`r(measure)'" == "RR"
}
if _rc == 0 {
    display as result "  PASS: K1 rrcd known-answer bias factor"
    local ++pass_count
}
else {
    display as error "  FAIL: K1 rrcd known-answer bias factor (error `=_rc')"
    local ++fail_count
}

**# K2: Greenland rrud parameterization matches its closed form
local ++test_count
capture noisily {
    * estimate=3, p1=.75, p0=.25, rrud=5
    * BF = (.75*5 + .25)/(.25*5 + .75) = 4/2 = 2
    qba_confound, estimate(3) measure(OR) p1(.75) p0(.25) rrud(5)
    _assert_close `=r(bias_factor)' 2 1e-12
    _assert_close `=r(corrected)' 1.5 1e-12
    _assert_close `=r(rrud)' 5 1e-12
    assert "`r(measure)'" == "OR"

    qba_confound, estimate(3) measure(OR) p1(.75) p0(.25) rrcd(5)
    local bf_rrcd = r(bias_factor)
    qba_confound, estimate(3) measure(OR) p1(.75) p0(.25) rrud(5)
    _assert_close `=r(bias_factor)' `bf_rrcd' 1e-12
}
if _rc == 0 {
    display as result "  PASS: K2 rrud known-answer and rrcd equivalence"
    local ++pass_count
}
else {
    display as error "  FAIL: K2 rrud known-answer (error `=_rc')"
    local ++fail_count
}

**# K3: Protective confounder-disease association
local ++test_count
capture noisily {
    * estimate=2, p1=.6, p0=.2, rrcd=.5
    * BF = (.6*(-.5)+1)/(.2*(-.5)+1) = .7/.9 = 7/9
    * corrected = 2/(7/9) = 18/7
    qba_confound, estimate(2) p1(.6) p0(.2) rrcd(.5)
    _assert_close `=r(bias_factor)' `=7/9' 1e-12
    _assert_close `=r(corrected)' `=18/7' 1e-12
}
if _rc == 0 {
    display as result "  PASS: K3 protective confounder known-answer"
    local ++pass_count
}
else {
    display as error "  FAIL: K3 protective confounder (error `=_rc')"
    local ++fail_count
}

**# K4: E-value point and CI formulas
local ++test_count
capture noisily {
    * Point: RR=4, E = 4 + sqrt(4*(4-1)).
    * CI: bound=1.25, E = 1.25 + sqrt(1.25*(1.25-1)).
    qba_confound, estimate(4) evalue ci_bound(1.25)
    _assert_close `=r(evalue)' `=4 + sqrt(12)' 1e-12
    _assert_close `=r(evalue_ci)' `=1.25 + sqrt(1.25*.25)' 1e-12

    * Protective point estimate uses the reciprocal; CI crossing the null is 1.
    qba_confound, estimate(.25) evalue ci_bound(1.1)
    _assert_close `=r(evalue)' `=4 + sqrt(12)' 1e-12
    _assert_close `=r(evalue_ci)' 1 1e-12

    * At the null point estimate, use the lower model limit nearest the null.
    * The interval crosses 1, so its E-value is exactly 1.
    _post_onecoef, cmd(logit) b(0) se(.2) coef(x)
    qba_confound, from_model evalue
    _assert_close `=r(observed)' 1 1e-12
    _assert_close `=r(evalue)' 1 1e-12
    _assert_close `=r(evalue_ci)' 1 1e-12
}
if _rc == 0 {
    display as result "  PASS: K4 E-value known formulas"
    local ++pass_count
}
else {
    display as error "  FAIL: K4 E-value known formulas (error `=_rc')"
    local ++fail_count
}

**# K5: from_model log-scale command handling
local ++test_count
capture noisily {
    local z = invnormal(.975)
    local b = ln(3)
    local se = .2
    local bf = 2

    foreach cmd in logistic logit {
        _post_onecoef, cmd(`cmd') b(`b') se(`se') coef(x)
        qba_confound, from_model p1(.75) p0(.25) rrcd(5)
        assert "`r(measure)'" == "OR"
        _assert_close `=r(observed)' 3 1e-12
        _assert_close `=r(corrected)' 1.5 1e-12
        _assert_close `=r(ci_lower)' `=exp(`b' - `z' * `se')' 1e-12
        _assert_close `=r(ci_upper)' `=exp(`b' + `z' * `se')' 1e-12
    }

    _post_onecoef, cmd(poisson) b(`b') se(`se') coef(x)
    qba_confound, from_model p1(.75) p0(.25) rrcd(5)
    assert "`r(measure)'" == "RR"
    _assert_close `=r(observed)' 3 1e-12
    _assert_close `=r(corrected)' 1.5 1e-12

    _post_onecoef, cmd(cloglog) b(`b') se(`se') coef(x)
    capture qba_confound, from_model p1(.75) p0(.25) rrcd(5)
    assert _rc == 198

    _post_onecoef, cmd(cloglog) b(`b') se(`se') coef(x)
    capture qba_confound, from_model measure(RR) p1(.75) p0(.25) rrcd(5)
    assert _rc == 198
}
if _rc == 0 {
    display as result "  PASS: K5 from_model log-scale family known answers"
    local ++pass_count
}
else {
    display as error "  FAIL: K5 from_model log-scale family (error `=_rc')"
    local ++fail_count
}

**# K6: from_model linear subtractive correction
local ++test_count
capture noisily {
    local z = invnormal(.975)
    _post_onecoef, cmd(regress) b(4) se(.5) coef(x)
    qba_confound, from_model p1(.75) p0(.25) confeffect(6)
    * corrected = 4 - (.75 - .25) * 6 = 1
    _assert_close `=r(observed)' 4 1e-12
    _assert_close `=r(corrected)' 1 1e-12
    _assert_close `=r(confeffect)' 6 1e-12
    _assert_close `=r(ci_lower)' `=4 - `z' * .5' 1e-12
    _assert_close `=r(ci_upper)' `=4 + `z' * .5' 1e-12
    assert "`r(measure)'" == "coefficient"
    assert "`r(correction_type)'" == "subtractive"
}
if _rc == 0 {
    display as result "  PASS: K6 from_model linear subtractive known answer"
    local ++pass_count
}
else {
    display as error "  FAIL: K6 from_model linear subtractive (error `=_rc')"
    local ++fail_count
}

**# K7: Common outcome with no exposure effect within either U stratum
* Risk is .6 with U and .2 without U. U prevalence .8 vs .2 yields
* 52/100 vs 28/100 events. Among noncases U prevalence is 32/48 vs 8/72.
local ++test_count
capture noisily {
    qba_confound, estimate(1.8571428571428572) measure(RR) p1(.8) p0(.2) rrcd(3)
    assert abs(r(corrected) - 1) < 1e-12
    qba_confound, estimate(2.7857142857142857) measure(OR) ///
        p1(.6666666666666666) p0(.1111111111111111) rrcd(6)
    assert abs(r(corrected) - 1) < 1e-12
    * Applying cohort RR inputs to the crude OR leaves an apparent effect.
    * The E-value conversion does not change this sensitivity calculation.
    qba_confound, estimate(2.7857142857142857) measure(OR) ///
        p1(.8) p0(.2) rrcd(3) evalue commonoutcome
    assert abs(r(corrected) - 1.5) < 1e-12
    assert abs(r(evalue_rr) - sqrt(39/14)) < 1e-12
}
if _rc == 0 {
    display as result "  PASS: K7 ratio input scales"
    local ++pass_count
}
else {
    display as error "  FAIL: K7 ratio input scales (error `=_rc')"
    local ++fail_count
}

**# K8: Flag the approximation for cohort inputs on odds and hazard scales
local ++test_count
capture noisily {
    tempfile notes
    foreach mode in OR HR multi {
        log using "`notes'", name(_qbascale) replace text
        if "`mode'" == "multi" {
            qba_multi, a(52) b(28) c(48) d(72) p1(.8) p0(.2) rrcd(3) reps(100)
            assert abs(r(corrected) - 1.5) < 1e-12
        }
        else {
            local sim = cond("`mode'" == "HR", "reps(100)", "")
            qba_confound, estimate(2) measure(`mode') p1(.8) p0(.2) rrcd(3) `sim'
        }
        log close _qbascale
        assert strpos(fileread("`notes'"), "RR bias factor gives an approximate")
    }
}
if _rc == 0 {
    display as result "  PASS: K8 approximation notice"
    local ++pass_count
}
else {
    local rc = _rc
    capture log close _qbascale
    display as error "  FAIL: K8 approximation notice (error `rc')"
    local ++fail_count
}

`qa_restore'

display as result "Results: `pass_count'/`test_count' passed, `fail_count' failed"
if `fail_count' > 0 {
    display as error "SOME TESTS FAILED"
    display "RESULT: validation_qba_known_confound tests=`test_count' pass=`pass_count' fail=`fail_count'"
    exit 1
}
display as result "ALL TESTS PASSED"
display "RESULT: validation_qba_known_confound tests=`test_count' pass=`pass_count' fail=`fail_count'"
