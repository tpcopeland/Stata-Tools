*! test_qba_confound_review.do -- boundary arithmetic and model input regressions
*! Author: Timothy P Copeland, Karolinska Institutet
* Usage: from qba/qa, run stata-mp -b do test_qba_confound_review.do
version 16.0
clear all

do "_qba_qa_common.do"
_qba_qa_bootstrap, isolated
local orig_plus `"`r(orig_plus)'"'
local orig_personal `"`r(orig_personal)'"'
local plusdir `"`r(plusdir)'"'
local personaldir `"`r(personaldir)'"'
local tests 0
local pass 0
local fail 0

**# With complete separation of prevalences, the bias factor is RR or 1/RR.
local ++tests
capture noisily {
    clear
    set obs 1
    foreach option in rrcd rrud {
        qba_confound, estimate(2) p1(1) p0(0) `option'(1e-20)
        assert !missing(r(corrected), r(ratio), r(bias_factor))
        assert abs(r(bias_factor)/1e-20 - 1) < 1e-14
        assert abs(r(ratio)/1e20 - 1) < 1e-14
        assert abs(r(corrected)/2e20 - 1) < 1e-14
        qba_confound, estimate(2) p1(0) p0(1) `option'(1e-20)
        assert !missing(r(corrected), r(bias_factor))
        assert abs(r(bias_factor)/1e20 - 1) < 1e-14
        assert abs(r(corrected)/2e-20 - 1) < 1e-14
    }
}
if _rc {
    local ++fail
    display as error "FAIL: simple correction lost a small positive risk ratio"
}
else local ++pass

**# Check every saved draw against the same limiting case.
local ++tests
capture noisily {
    clear
    set obs 1
    tempfile draws
    foreach option in rrcd rrud {
        qba_confound, estimate(2) p1(1) p0(0) `option'(1e-20) ///
            reps(100) saving("`draws'", replace)
        assert r(n_valid) == 100 & r(n_draw_invalid) == 0
        assert !missing(r(corrected)) & abs(r(corrected)/2e20 - 1) < 1e-14
        use "`draws'", clear
        assert _N == 100
        assert !missing(corrected_rr, bias_factor)
        assert abs(corrected_rr/2e20 - 1) < 1e-14
        assert abs(bias_factor/1e-20 - 1) < 1e-14
    }
}
if _rc {
    local ++fail
    display as error "FAIL: simulation lost a small positive risk ratio"
}
else local ++pass

**# At these magnitudes the E-value differs from twice the RR by less than one ulp.
local ++tests
capture noisily {
    clear
    set obs 1
    foreach sign in + - {
        qba_confound, estimate(1e`sign'200) evalue ci_bound(1e`sign'180)
        assert !missing(r(evalue), r(evalue_ci))
        assert abs(r(evalue)/2e200 - 1) < 1e-14
        assert abs(r(evalue_ci)/2e180 - 1) < 1e-14
    }
}
if _rc {
    local ++fail
    display as error "FAIL: large finite E-values overflowed an intermediate product"
}
else local ++pass

**# Table 2 for a very small HR is ln(2)*sqrt(HR) to double precision.
local ++tests
capture noisily {
    clear
    set obs 1
    foreach sign in + - {
        qba_confound, estimate(1e`sign'100) measure(HR) commonoutcome ///
            evalue ci_bound(1e`sign'90)
        assert "`r(evalue_conv)'" == "hrcommon"
        assert !missing(r(evalue_rr), r(evalue), r(evalue_ci))
        assert abs(r(evalue) * ln(2)/2e50 - 1) < 1e-14
        assert abs(r(evalue_ci) * ln(2)/2e45 - 1) < 1e-14
        if "`sign'" == "-" assert abs(r(evalue_rr)/1e-50/ln(2) - 1) < 1e-14
        else assert abs(r(evalue_rr)*ln(2)/1e50 - 1) < 1e-14
    }
}
if _rc {
    local ++fail
    display as error "FAIL: common-outcome HR conversion cancelled to zero"
}
else local ++pass

**# A result outside double precision must not be posted as missing.
local ++tests
capture noisily {
    clear
    set obs 1
    local state "`c(varabbrev)'"
    capture noisily qba_confound, estimate(1e300) p1(1) p0(0) rrud(1e-20)
    assert _rc == 198
    assert "`c(varabbrev)'" == "`state'"
    capture noisily qba_confound, estimate(5e307) evalue
    assert _rc == 198
    assert "`c(varabbrev)'" == "`state'"
}
if _rc {
    local ++fail
    display as error "FAIL: unrepresentable result accepted"
}
else local ++pass

**# A stopped optimizer can leave a coefficient and SE in e().
local ++tests
capture noisily {
    sysuse auto, clear
    quietly logit foreign mpg, iterate(0)
    assert e(converged) == 0 & !missing(_b[mpg])
    tempname initial
    scalar `initial' = _b[mpg]
    capture noisily qba_confound, from_model evalue
    assert _rc == 430
    assert "`e(cmd)'" == "logit" & _b[mpg] == `initial' & e(converged) == 0
    quietly logit foreign mpg
    qba_confound, from_model evalue
    assert e(converged) == 1 & !missing(r(observed), exp(_b[mpg]))
    assert reldif(r(observed), exp(_b[mpg])) < 1e-13
}
if _rc {
    local ++fail
    display as error "FAIL: unconverged coefficient accepted"
}
else local ++pass

**# A supplied limit cannot replace a model-derived CI in the E-value.
local ++tests
capture noisily {
    sysuse auto, clear
    quietly logit foreign mpg
    tempname original
    scalar `original' = _b[mpg]
    capture noisily qba_confound, from_model evalue ci_bound(1)
    assert _rc == 198
    assert "`e(cmd)'" == "logit" & _b[mpg] == `original'
    qba_confound, from_model evalue
    assert !missing(r(ci_lower), r(evalue_ci))
    assert r(ci_lower) > 1 & r(evalue_ci) > 1
}
if _rc {
    local ++fail
    display as error "FAIL: model CI silently overridden"
}
else local ++pass

**# Failed simulations leave the caller's random stream and active model intact.
do "_qa_state.do"
foreach scenario in seed draws {
    local ++tests
    capture noisily {
        sysuse auto, clear
        quietly regress price weight
        set seed 9328
        qa_state_snapshot, tag(qba_rng)
        if "`scenario'" == "seed" {
            capture noisily qba_confound, estimate(2) p1(.6) p0(.2) ///
                rrcd(3) reps(10) seed(4937)
            local rc = _rc
        }
        else {
            capture noisily qba_confound, estimate(2) p1(.6) p0(.2) ///
                rrcd(3) reps(100) dist_p1("uniform 1.1 1.5")
            local rc = _rc
        }
        assert `rc' == 198
        qa_state_compare, tag(qba_rng)
    }
    if _rc {
        local ++fail
        display as error "FAIL: rejected simulation changed the session (`scenario')"
    }
    else local ++pass
}

**# Saving failure occurs after calculation and consumes the same draws.
local ++tests
capture noisily {
    sysuse auto, clear
    tempfile exists
    save "`exists'", replace
    local opts estimate(2) p1(.6) p0(.2) rrcd(3) reps(100) seed(372)
    set seed 9328
    local before = c(rngstate)
    qba_confound, `opts' dist_p1("uniform .4 .8")
    local after = c(rngstate)
    tempname corrected
    scalar `corrected' = r(corrected)
    assert "`after'" != "`before'" & !missing(`corrected')
    set seed 9328
    capture noisily qba_confound, `opts' dist_p1("uniform .4 .8") saving("`exists'")
    assert _rc == 602
    assert "`after'" == c(rngstate) & r(corrected) == `corrected'
}
if _rc {
    local ++fail
    display as error "FAIL: save error rolled back a successful simulation"
}
else local ++pass

capture program drop _qba_review_contract
program define _qba_review_contract, eclass
    version 16.0
    syntax , [MEAsure(string) EFFECT(string) QBA(string) LO(real 1.1) HI(real 3)]
    tempname b
    matrix `b' = (2)
    ereturn post `b'
    ereturn local cmd "tmle"
    ereturn local measure "`measure'"
    ereturn local effect_measure "`effect'"
    ereturn local qba_measure "`qba'"
    ereturn scalar tau = 2
    ereturn scalar ci_lo = `lo'
    ereturn scalar ci_hi = `hi'
    ereturn scalar level = 90
end

**# Effect declarations must be recognized, consistent and preserved.
foreach invalid in unknown conflict relabel {
    local ++tests
    capture noisily {
        clear
        set obs 1
        if "`invalid'" == "unknown" {
            _qba_review_contract, measure(probit)
            capture noisily qba_confound, p1(.4) p0(.2) confeffect(.5)
            local rc = _rc
        }
        else if "`invalid'" == "conflict" {
            _qba_review_contract, measure(RR) effect("risk ratio") qba(OR)
            capture noisily qba_confound, evalue
            local rc = _rc
        }
        else {
            _qba_review_contract, measure(OR)
            capture noisily qba_confound, measure(RR) evalue commonoutcome
            local rc = _rc
        }
        assert `rc' == 198
        assert e(tau) == 2 & "`e(cmd)'" == "tmle"
        _qba_review_contract, measure(OR) effect("odds ratio") qba(odds_ratio)
        qba_confound, evalue commonoutcome
        assert "`r(measure)'" == "OR" & "`r(evalue_conv)'" == "sqrtor"
        assert !missing(r(evalue_rr)) & abs(r(evalue_rr) - sqrt(2)) < 1e-14
    }
    if _rc {
        local ++fail
        display as error "FAIL: estimator measure (`invalid')"
    }
    else local ++pass
}

**# A reversed interval cannot supply a confidence-limit E-value.
local ++tests
capture noisily {
    clear
    set obs 1
    _qba_review_contract, measure(RR) lo(3) hi(1.1)
    qba_confound, evalue
    assert missing(r(ci_lower)) & missing(r(ci_upper)) & missing(r(evalue_ci))
    assert !missing(r(evalue)) & abs(r(evalue) - 2 - sqrt(2)) < 1e-14
}
if _rc {
    local ++fail
    display as error "FAIL: reversed contract CI accepted"
}
else local ++pass

**# A contract CI has its own confidence level and does not change with level().
local ++tests
capture noisily {
    clear
    set obs 1
    tempfile shown
    tempname handle
    _qba_review_contract, measure(RR)
    quietly log using "`shown'", text name(`handle') replace
    capture noisily qba_confound, evalue level(99)
    local rc = _rc
    local intact = (r(ci_lower) == 1.1 & r(ci_upper) == 3)
    quietly log close `handle'
    assert `rc' == 0
    _qba_qa_assert_file_contains using "`shown'", pattern("90% CI")
    assert `intact'
}
if _rc {
    local ++fail
    display as error "FAIL: source CI printed with a different confidence level"
}
else local ++pass

**# The documented mixed and population-averaged wrappers identify the fit in e(cmd2).
foreach fit in melogit mepoisson xtlogit xtpoisson xtnbreg {
    local ++tests
    capture noisily {
        clear
        set obs 360
        set seed 229123
        generate int centre = ceil(_n/12)
        generate byte exposed = mod(_n, 2)
        generate double eta = -1 + mod(centre, 3) + .5 * exposed
        if inlist("`fit'", "melogit", "xtlogit") {
            generate byte y = runiform() < invlogit(eta)
            local target OR
        }
        else {
            generate double y = rpoisson(exp(eta))
            local target RR
        }
        if inlist("`fit'", "melogit", "mepoisson") {
            quietly `fit' y exposed || centre:, nolog
            assert e(converged) == 1 & "`e(cmd)'" == "meglm"
        }
        else {
            quietly xtset centre
            quietly `fit' y exposed, pa nolog
            assert e(rc) == 0 & "`e(cmd)'" == "xtgee"
        }
        assert "`e(cmd2)'" == "`fit'"
        tempname expected se
        scalar `expected' = exp(_b[exposed])
        scalar `se' = _se[exposed]
        qba_confound, from_model evalue
        assert "`r(measure)'" == "`target'"
        assert !missing(r(observed), r(se), `expected', `se')
        assert reldif(r(observed), `expected') < 1e-13
        assert reldif(r(se), `se') < 1e-13
        assert "`e(cmd2)'" == "`fit'" & _se[exposed] == `se'
    }
    if _rc {
        local ++fail
        display as error "FAIL: `fit' main equation did not resolve"
    }
    else local ++pass
}

**# A one-ulp confidence limit above 1 must not be rounded to the null.
capture program drop _qba_precise_contract
program define _qba_precise_contract, eclass
    version 16.0
    tempname b
    matrix `b' = (1)
    ereturn post `b'
    ereturn local cmd "ltmle"
    ereturn local measure "RR"
    ereturn scalar tau = 1 + 2*c(epsdouble)
    ereturn scalar ci_lo = 1 + c(epsdouble)
    ereturn scalar ci_hi = 1 + 3*c(epsdouble)
    ereturn scalar se = (1 + c(epsdouble)) / 8
end

local ++tests
capture noisily {
    clear
    set obs 1
    _qba_precise_contract
    qba_confound, evalue
    assert r(observed) == e(tau) & r(se) == e(se)
    assert r(ci_lower) == e(ci_lo) & r(ci_upper) == e(ci_hi)
    assert !missing(r(evalue), r(evalue_ci))
    assert r(evalue) > r(evalue_ci) & r(evalue_ci) > 1
}
if _rc {
    local ++fail
    display as error "FAIL: contract values rounded across the null"
}
else local ++pass

**# Agreement of the additive scale alone cannot resolve conflicting estimands.
local ++tests
capture noisily {
    clear
    set obs 1
    _qba_review_contract, measure(RD) effect(MD)
    capture noisily qba_confound, p1(.6) p0(.1) confeffect(.5)
    assert _rc == 198
    assert "`e(measure)'" == "RD" & "`e(effect_measure)'" == "MD"
    _qba_review_contract, measure(RD) effect("risk difference")
    qba_confound, p1(.6) p0(.1) confeffect(.5)
    assert r(corrected) == 1.75 & "`r(measure)'" == "coefficient"
}
if _rc {
    local ++fail
    display as error "FAIL: conflicting additive declarations"
}
else local ++pass

**# A time interaction or covariate-dependent shape can preclude a single HR.
foreach model in cox shape factor {
    local ++tests
    capture noisily {
        sysuse cancer, clear
        quietly stset studytime, failure(died)
        local target age
        local constant drug
        if "`model'" == "cox" quietly stcox age drug, tvc(age) texp(ln(_t))
        if "`model'" == "shape" quietly streg age drug, dist(weibull) ancillary(age)
        if "`model'" == "factor" {
            quietly stcox age i.drug, tvc(drug)
            local target 2.drug
            local constant age
        }
        tempname b
        scalar `b' = _b[`constant']
        capture noisily qba_confound, from_model coef(`target') evalue
        assert _rc == 198
        assert e(converged) == 1 & _b[`constant'] == `b'
        qba_confound, from_model coef(`constant') evalue
        assert "`r(measure)'" == "HR"
        assert !missing(r(observed), `b', exp(`b'))
        assert reldif(r(observed), exp(`b')) < 1e-13
    }
    if _rc {
        local ++fail
        display as error "FAIL: a time-dependent `model' effect was reported as a constant HR"
    }
    else local ++pass
}

**# With only a tvc equation there is no constant coefficient to select.
local ++tests
capture noisily {
    sysuse cancer, clear
    quietly stset studytime, failure(died)
    quietly stcox, tvc(age) estimate
    local stripe : coleq e(b)
    assert "`stripe'" == "tvc" & e(converged) == 1
    capture noisily qba_confound, from_model evalue
    assert _rc == 198
    assert "`e(cmd2)'" == "stcox" & !missing(_b[tvc:age])
}
if _rc {
    local ++fail
    display as error "FAIL: a tvc-only Cox model entered main-equation lookup"
}
else local ++pass

**# Saturated regress has a point estimate, but Stata cannot estimate uncertainty.
local ++tests
capture noisily {
    sysuse auto, clear
    quietly regress price weight in 1/2
    tempname model
    matrix `model' = r(table)
    assert e(df_r) == 0 & !missing(`model'[1,1])
    assert missing(`model'[2,1]) & missing(`model'[5,1]) & missing(`model'[6,1])
    foreach mode in simple probabilistic {
        local opts ""
        if "`mode'" == "probabilistic" local opts reps(100)
        qba_confound, from_model p1(.6) p0(.2) confeffect(.2) `opts'
        assert r(observed) == `model'[1,1]
        assert !missing(r(corrected)) & abs(r(corrected) - (`model'[1,1] - .08)) < 1e-13
        assert missing(r(se))
        if "`mode'" == "simple" assert missing(r(ci_lower)) & missing(r(ci_upper))
        else assert r(ci_lower) == r(corrected) & r(ci_upper) == r(corrected)
    }
}
if _rc {
    local ++fail
    display as error "FAIL: zero residual degrees of freedom yielded spurious precision"
}
else local ++pass

**# A finite log-scale interval can cross zero but overflow on the OR scale.
local ++tests
capture noisily {
    clear
    set obs 16
    generate double x = mod(_n, 2) * .0001
    generate byte y = mod(floor((_n - 1) / 2), 2)
    quietly logit y x
    assert _b[x] == 0 & _se[x] > 1000 & !missing(_se[x])
    qba_confound, from_model evalue
    assert r(observed) == 1 & r(evalue) == 1 & r(evalue_ci) == 1
    assert r(se) == _se[x] & missing(r(ci_lower)) & missing(r(ci_upper))
}
if _rc {
    local ++fail
    display as error "FAIL: an unrepresentable OR interval lost its null-crossing E-value"
}
else local ++pass

_qba_qa_restore_isolation, origplus("`orig_plus'") origpersonal("`orig_personal'") ///
    plusdir("`plusdir'") personaldir("`personaldir'") uninstall

display "RESULT: test_qba_confound_review tests=`tests' pass=`pass' fail=`fail'"
if `fail' exit 1
