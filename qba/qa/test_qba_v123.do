* test_qba_v123.do -- Zero cells after rounding, failed fits and measure labels
* Package: qba (Quantitative Bias Analysis)
* Usage: run from qba/qa in batch mode, or through run_all.do
*
* Every zero cell below is exact in integer arithmetic. With specificity
* written as s/100, the corrected positive count is zero when
* s * x / fx == (100 - s) * y / fy. Each case prints one CASE line.

clear all
set graphics off

* === Bootstrap ===
capture do "_qba_qa_common.do"
if _rc {
    do "qa/_qba_qa_common.do"
}
_qba_qa_bootstrap
local qa_restore `"`r(restore)'"'
local pkg_dir `"`r(pkg_dir)'"'

local tests = 0
local fail = 0

**# V123.1 sampling fractions: simple correction
* Columns: side, observed x, observed y, rate, case fraction, control fraction.
* sp puts the zero in the unexposed cases, se in the unexposed non-cases.
foreach spec in "sp 10 90 .9 .03 .03" "sp 1 9 .9 .3 .3" "sp 3 9 .9 .3 .1" ///
    "sp 5 20 .8 .07 .07" "se 90 10 .9 .03 .03" "se 9 3 .9 .1 .3" "se 17 3 .85 .7 .7" {
    tokenize `spec'
    foreach measure in OR RR {
        local ++tests
        capture noisily {
            clear
            local rates "seca(.95) spca(`4')"
            local zero b
            local other d
            if "`1'" == "se" {
                local rates "seca(`4') spca(.95)"
                local zero d
                local other b
            }
            quietly qba_misclass, a(50) c(60) b(`2') d(`3') `rates' ///
                type(outcome) measure(`measure') fcase(`5') fctrl(`6')
            display "CASE V123.1 `spec' `measure': zero cell=" ///
                r(corrected_`zero') " corrected=" r(corrected)
            assert r(corrected_`zero') == 0
            * The other cell holds the whole stratum.
            assert !missing(r(corrected_`other'), `2'/`5' + `3'/`6') & ///
                reldif(r(corrected_`other'), `2'/`5' + `3'/`6') < 1e-12
            assert missing(r(corrected)) & missing(r(ratio))
        }
        if _rc {
            local ++fail
            display as error "FAIL: V123.1 `spec' `measure'"
        }
        else display as result "PASS: V123.1 `spec' `measure'"
    }
}

**# V123.2 sampling fractions: every simulated table is incompatible
foreach spec in "10 90 .9 .03 .03" "1 9 .9 .3 .3" "3 9 .9 .3 .1" {
    tokenize `spec'
    local ++tests
    capture noisily {
        clear
        capture qba_misclass, a(50) c(60) b(`1') d(`2') seca(.95) spca(`3') ///
            type(outcome) fcase(`4') fctrl(`5') reps(100)
        local rc = _rc
        display "CASE V123.2 `spec': rc=" `rc' " corrected=" r(corrected)
        assert `rc' == 198
    }
    if _rc {
        local ++fail
        display as error "FAIL: V123.2 `spec'"
    }
    else display as result "PASS: V123.2 `spec'"
}

**# V123.3 fractional counts entered directly
* x/10 and 9x/10 are an exact 1:9 split. The other stratum stays positive.
local ++tests
capture noisily {
    clear
    local bad = 0
    local n = 0
    forvalues x = 1/99 {
        if mod(`x', 10) == 0 continue
        local x1 = string(`x' / 10, "%3.1f")
        local y1 = string(9 * `x' / 10, "%4.1f")
        foreach type in exposure outcome {
            local table "a(`x1') b(`y1') c(60) d(70)"
            if "`type'" == "outcome" local table "a(`x1') c(`y1') b(60) d(70)"
            quietly qba_misclass, `table' seca(.8) spca(.9) type(`type')
            local ++n
            if r(corrected_a) != 0 | !missing(r(corrected)) local ++bad
        }
    }
    display "CASE V123.3 fractional counts: tables=`n' nonzero=`bad'"
    assert `n' == 180 & `bad' == 0
}
if _rc {
    local ++fail
    display as error "FAIL: V123.3 fractional counts"
}
else display as result "PASS: V123.3 fractional counts"

**# V123.4 selection before misclassification
* Columns: axis, observed x, observed y, specificity, selection probabilities.
foreach spec in "outcome 5 20 .8 .3 .3" "outcome 10 90 .9 .7 .7" "outcome 3 9 .9 .3 .1" ///
    "exposure 5 20 .8 .3 .3" "exposure 10 90 .9 .7 .7" {
    tokenize `spec'
    foreach draws in constant uniform {
        local ++tests
        capture noisily {
            clear
            local table "a(50) c(60) b(`2') d(`3')"
            local probs "sela(.9) selb(`5') selc(.9) seld(`6')"
            if "`1'" == "exposure" {
                local table "a(50) b(60) c(`2') d(`3')"
                local probs "sela(.9) selb(.9) selc(`5') seld(`6')"
            }
            local dist ""
            if "`draws'" == "uniform" local dist "dist_sela(uniform .7 .9)"
            capture qba_multi, `table' seca(.9) spca(`4') mctype(`1') `probs' ///
                order(selection misclass) reps(200) seed(12) `dist'
            local rc = _rc
            display "CASE V123.4 `spec' `draws': rc=" `rc' ///
                " median=" r(corrected) " n_valid=" r(n_valid)
            assert `rc' == 198
        }
        if _rc {
            local ++fail
            display as error "FAIL: V123.4 `spec' `draws'"
        }
        else display as result "PASS: V123.4 `spec' `draws'"
    }
}

**# V123.5 interpolated rates: tornado curve against integer arithmetic
* One stratum is split 15:85, so the zero is at .85 in both sweeps.
foreach rate in sp se {
    local ++tests
    capture noisily {
        clear
        local table "a(50) b(60) c(15) d(85) base_se(.9)"
        if "`rate'" == "se" local table "a(60) b(50) c(85) d(15) base_sp(.9)"
        qba_plot, tornado `table' param1(`rate') range1(.8 1) steps(21)
        local n_missing = r(n_missing)
        serset use, clear
        assert _N == 21
        sort param_value
        * k is the swept rate in percent. The other rate is 90 percent.
        generate int k = 79 + _n
        assert !missing(param_value, k / 100) & reldif(param_value, k / 100) < 1e-14
        generate double truth = ((50*k - 60*(100 - k)) * (85*90 - 15*10)) / ///
            ((60*90 - 50*10) * (15*k - 85*(100 - k))) if k > 85
        * Exchanging the exposure labels inverts the odds ratio.
        if "`rate'" == "se" quietly replace truth = 1 / truth
        summarize corrected, meanonly
        display "CASE V123.5 tornado `rate': n_missing=`n_missing' min=" r(min) " max=" r(max)
        assert `n_missing' == 6
        assert missing(corrected) == missing(truth)
        assert !missing(corrected) & reldif(corrected, truth) < 1e-10 if !missing(truth)
    }
    if _rc {
        local ++fail
        display as error "FAIL: V123.5 tornado `rate'"
    }
    else display as result "PASS: V123.5 tornado `rate'"
    capture serset clear
}

**# V123.6 interpolated rates: tipping grid
* Every tile with Sp <= .85 is infeasible at all 21 sensitivities.
foreach first in sp se {
    local ++tests
    capture noisily {
        clear
        local second se
        if "`first'" == "se" local second sp
        qba_plot, tipping a(50) b(60) c(15) d(85) steps(21) ///
            param1(`first') range1(.8 1) param2(`second') range2(.8 1)
        display "CASE V123.6 tipping `first': n_missing=" r(n_missing)
        assert r(n_missing) == 6 * 21
    }
    if _rc {
        local ++fail
        display as error "FAIL: V123.6 tipping `first'"
    }
    else display as result "PASS: V123.6 tipping `first'"
}

**# V123.7 small but real counts survive the rounding allowance
* One observation, then about one part in 10^9 and 10^13, from the zero cell.
foreach spec in "10 89 .9 .03 .03" "10 90 .900000001 .03 .03" "10 90 .9000000000001 .3 .3" {
    tokenize `spec'
    local ++tests
    capture noisily {
        clear
        quietly qba_misclass, a(50) c(60) b(`1') d(`2') seca(.95) spca(`3') ///
            type(outcome) fcase(`4') fctrl(`5')
        display "CASE V123.7 `spec': cell=" r(corrected_b) " corrected=" r(corrected)
        local truth = (`3' * `1' - (1 - `3') * `2') / `4' / (.95 + `3' - 1)
        assert `truth' > 0 & abs(r(corrected_b) / `truth' - 1) < 1e-2
        assert !missing(r(corrected)) & r(corrected) > 0
    }
    if _rc {
        local ++fail
        display as error "FAIL: V123.7 `spec'"
    }
    else display as result "PASS: V123.7 `spec'"
}

**# V123.8 a failed fit reported only through e(rc)
capture program drop _v123_panel
program define _v123_panel
    clear
    set seed 1
    quietly set obs 400
    generate id = ceil(_n / 4)
    generate t = mod(_n - 1, 4) + 1
    generate double x = rnormal() + id / 100
    generate byte y = runiform() < invlogit(x + rnormal())
    generate n = rpoisson(exp(.5 * x))
    quietly xtset id t
end
foreach model in "glm y x, family(binomial) irls" "glm n x, family(poisson) irls" ///
    "xtlogit y x, pa" "xtpoisson n x, pa" {
    local ++tests
    capture noisily {
        _v123_panel
        capture `model' iterate(1)
        assert _rc == 430 & missing(e(converged)) & e(rc) == 430
        capture qba_confound, from_model p1(.4) p0(.2) rrcd(2) evalue
        local rc = _rc
        display "CASE V123.8 `model' iterate(1): rc=" `rc' " corrected=" r(corrected)
        assert `rc' == 430
        * The same model run to convergence is still corrected.
        quietly `model'
        assert missing(e(converged)) & e(rc) == 0
        local b = _b[x]
        quietly qba_confound, from_model p1(.4) p0(.2) rrcd(2)
        assert !missing(r(corrected), exp(`b') / (1.4 / 1.2)) & ///
            reldif(r(corrected), exp(`b') / (1.4 / 1.2)) < 1e-12
    }
    if _rc {
        local ++fail
        display as error "FAIL: V123.8 `model'"
    }
    else display as result "PASS: V123.8 `model'"
}

**# V123.9 a note marks a label that contradicts the model's scale
* Columns: note expected, resulting label, option, fitted model.
tempfile out
foreach spec in "1 OR measure(OR) poisson n x" "1 HR measure(HR) poisson n x" ///
    "1 OR measure(or) glm n x, family(poisson)" "1 RR measure(RR) logit y x" ///
    "1 IRR measure(IRR) logistic y x" "1 RR measure(RR) glm y x, family(binomial)" ///
    "0 RR measure(RR) poisson n x" "0 IRR measure(IRR) poisson n x" ///
    "0 RR none poisson n x" "0 IRR measure(IRR) glm n x, family(poisson)" ///
    "0 OR measure(OR) logit y x" "0 HR measure(HR) logit y x" "0 OR none logit y x" ///
    "0 HR measure(HR) stcox x" "0 HR none stcox x" {
    local ++tests
    capture noisily {
        _v123_panel
        gettoken want model : spec
        gettoken label model : model
        gettoken option model : model
        if "`option'" == "none" local option ""
        if strpos("`model'", "stcox") quietly stset t, failure(y)
        quietly `model'
        local b = exp(_b[x])
        quietly log using "`out'", replace text name(_v123)
        capture noisily qba_confound, from_model p1(.4) p0(.2) rrcd(2) ///
            evalue commonoutcome `option'
        local rc = _rc
        * log close replaces r().
        local measure "`r(measure)'"
        local observed = r(observed)
        local evalue_rr = r(evalue_rr)
        quietly log close _v123
        assert `rc' == 0
        local got = strpos(fileread("`out'"), "contradicts the active") > 0
        display "CASE V123.9 `spec': note=`got' measure=`measure' evalue_rr=`evalue_rr'"
        * The note changes no result: check label, estimate and conversion.
        assert "`measure'" == "`label'"
        assert !missing(`observed', `b') & reldif(`observed', `b') < 1e-12
        local rr = `b'
        if "`label'" == "OR" local rr = sqrt(`b')
        if "`label'" == "HR" local rr = (1 - .5^sqrt(`b')) / (1 - .5^sqrt(1/`b'))
        assert !missing(`evalue_rr', `rr') & reldif(`evalue_rr', `rr') < 1e-10
        assert `got' == `want'
    }
    if _rc {
        local ++fail
        display as error "FAIL: V123.9 `spec'"
    }
    else display as result "PASS: V123.9 `spec'"
}

**# V123.10 a direct estimate has no model scale to contradict
local ++tests
capture noisily {
    _v123_panel
    quietly poisson n x
    quietly log using "`out'", replace text name(_v123)
    capture noisily qba_confound, estimate(2) measure(OR) evalue commonoutcome
    local rc = _rc
    local evalue_rr = r(evalue_rr)
    quietly log close _v123
    display "CASE V123.10 estimate(): rc=`rc' evalue_rr=`evalue_rr'"
    assert `rc' == 0 & !missing(`evalue_rr', sqrt(2)) & reldif(`evalue_rr', sqrt(2)) < 1e-12
    assert !strpos(fileread("`out'"), "contradicts the active")
}
if _rc {
    local ++fail
    display as error "FAIL: V123.10 direct estimate"
}
else display as result "PASS: V123.10 direct estimate"

**# V123.11 the 1.2.2 entry states that from_model refuses ci_bound()
local ++tests
capture noisily {
    _v123_panel
    quietly logit y x
    capture qba_confound, from_model evalue ci_bound(1.01)
    assert _rc == 198
    local readme = fileread("`pkg_dir'/README.md")
    mata: st_local("found", strofreal(ustrregexm(st_local("readme"), ///
        "(?m)^- \*\*1\.2\.2\*\*.*from_model.*refuses .ci_bound\(\). with error 198")))
    display "CASE V123.11 changelog: found=`found'"
    assert `found' == 1
}
if _rc {
    local ++fail
    display as error "FAIL: V123.11 changelog"
}
else display as result "PASS: V123.11 changelog"

capture log close _v123
`qa_restore'
local pass = `tests' - `fail'
display "RESULT: test_qba_v123 tests=`tests' pass=`pass' fail=`fail'"
if `fail' exit 1
