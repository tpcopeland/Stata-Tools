* test_review_weights.do -- weight output safety, exclusion counts, and precision
* Author: Timothy P Copeland, Karolinska Institutet
* Usage: cd psdash/qa && stata-mp -b do test_review_weights.do

version 16.0
capture log close _all
log using test_review_weights.log, text replace nomsg
do "`c(pwd)'/_psdash_bootstrap.do"
quietly do "`qa_dir'/_qa_state.do"
local tests 0
local fail 0

**# Cleanup only owns score columns created by the current call
foreach path in success error {
    local ++tests
    capture noisily {
        clear
        set obs 12
        generate byte t = mod(_n, 2)
        generate double w = 1
        * Sibling of the temporary score name, already owned by the caller.
        generate long __000001_owned = 37 * _n
        if "`path'" == "error" replace w = -1 in 2
        qa_state_snapshot, tag(w_`path')
        capture psdash weights t, wvar(w)
        local got = _rc
        qa_state_compare, tag(w_`path')
        assert `got' == 110
        assert __000001_owned == 37 * _n
    }
    local rc = _rc
    if `rc' {
        local ++fail
        display as error "FAIL: weights cleanup on `path' (rc=`rc')"
    }
}

**# A new name under Stata's temporary prefix can disappear on return
foreach target in __000001_owned __000000 {
    local ++tests
    capture noisily {
        clear
        set obs 12
        generate byte t = mod(_n, 2)
        generate double w = _n/2
        capture psdash weights t, wvar(w) truncate(2) generate(`target') replace
        local got = _rc
        capture confirm variable `target', exact
        local absent = _rc
        display "Reserved `target' rc=`got', confirm=`absent'"
        assert `got' == 198 & `absent' == 111
        assert _N == 12 & w == _n/2
    }
    local rc = _rc
    if `rc' {
        local ++fail
        display as error "FAIL: reserved generated name `target' (rc=`rc')"
    }
}

foreach k in 2 3 {
    **# A reserved output name must never reach drop as a varlist
    local ++tests
    capture noisily {
        clear
        set obs 12
        generate byte t = mod(_n, `k')
        generate double w = _n/2
        qa_state_snapshot, tag(w_reserved`k')
        capture psdash weights t, wvar(w) truncate(2) generate(_all) replace
        local got = _rc
        display "Reserved target K=`k' rc=`got', N=" _N
        qa_state_compare, tag(w_reserved`k')
        assert `got' == 198
        assert _N == 12 & w == _n/2
    }
    local rc = _rc
    if `rc' {
        local ++fail
        display as error "FAIL: reserved target K=`k' (rc=`rc')"
    }

    **# A finite, nonzero score can have an unrepresentable reciprocal
    local ++tests
    capture noisily {
        clear
        set obs 12
        generate byte t = mod(_n, `k')
        generate double p1 = cond(_n == 1, 1e-308, 1/`k')
        assert p1[1] > 0 & !missing(p1[1]) & missing(1/p1[1])
        local cmd "t p1"
        if `k' == 3 {
            generate double p0 = (1-p1)/2
            generate double p2 = p0
            local cmd "t, psvars(p0 p1 p2)"
        }
        capture psdash weights `cmd'
        local got = _rc
        display "Overflow K=`k' rc=`got', N=" r(N)
        assert `got' == 459
        if `k' == 2 quietly psdash weights t p1 in 2/12
        else quietly psdash weights t in 2/12, psvars(p0 p1 p2)
        assert r(N) == 11 & abs(r(ess) - 11) < 1e-12
    }
    local rc = _rc
    if `rc' {
        local ++fail
        display as error "FAIL: undefined auto weight K=`k' (rc=`rc')"
    }

    **# A one-ULP exceedance counts, triggers the finding, and survives trim
    local ++tests
    capture noisily {
        clear
        set obs 12
        generate byte t = mod(_n, `k')
        generate double w = 20 + 2^-48
        assert w > 20
        quietly psdash weights t, wvar(w) trim(75) generate(capped)
        display "Very extreme K=`k' count=" r(n_very_extreme) " findings=`r(warnings)'"
        assert r(n_very_extreme) == 12
        assert strpos("`r(warnings)'", "max weight exceeds 20") > 0
        assert r(max_wt) == w[1] & r(p99) == w[1] & r(min_wt) == w[1]
        assert r(new_max) == w[1] & r(new_min) == w[1]
        assert capped == w
        quietly replace w = 21
        quietly psdash weights t, wvar(w) extreme(10 20.000000000000004)
        assert strpos("`r(warnings)'", "max weight exceeds 20.000000000000004") > 0
    }
    local rc = _rc
    if `rc' {
        local ++fail
        display as error "FAIL: exact extreme weight K=`k' (rc=`rc')"
    }
}

**# ESS at an exact decision boundary must not round in a local macro
* For five unit weights and one two, sum(w)=7 and sum(w^2)=9.
foreach k in 2 3 {
    local ++tests
    capture noisily {
        clear
        set obs 6
        generate byte t = mod(_n, `k')
        generate double w = 1 + (_n == 6)
        quietly psdash weights t, wvar(w) truncate(2) generate(out)
        display "ESS K=`k' expected=" %21x (49/9) " observed=" %21x r(ess)
        display "ESS% expected=" %21x (4900/54) " observed=" %21x r(ess_pct)
        assert r(ess) == 49/9 & r(ess_pct) == 4900/54
        assert r(new_ess) == 49/9 & r(new_ess_pct) == 4900/54
        assert out == w
        if `k' == 2 {
            assert r(ess_control) == 16/6 & r(ess_pct_control) == 1600/18
        }
        else {
            assert r(ess_group_0) == 9/5 & r(ess_pct_group_0) == 90
        }
        * With seventeen ones and one four, carrying a rounded ESS into
        * 100*ESS/N can put the percentage below its exact boundary.
        clear
        set obs 18
        generate byte t = mod(_n, `k')
        generate double w = 1 + 3*(_n == 18)
        quietly psdash weights t, wvar(w) truncate(4) generate(out)
        display "Boundary ESS% expected=" %21x (44100/594) " observed=" %21x r(ess_pct)
        assert r(ess) == 441/33 & r(ess_pct) == 44100/594
        assert r(new_ess) == 441/33 & r(new_ess_pct) == 44100/594
        assert r(n_warnings) == 0 & out == w
    }
    local rc = _rc
    if `rc' {
        local ++fail
        display as error "FAIL: exact ESS K=`k' (rc=`rc')"
    }
}

local ++tests
capture noisily {
    clear
    set obs 12
    generate byte t = mod(_n, 2)
    generate byte period = _n > 6
    generate byte keep = 1
    generate double ps = .5
    generate double w = 1 + (mod(_n, 6) == 0)
    quietly _psdash_ltmle_diagnostics, treatment(t) period(period) ///
        psvar(ps) wvar(w) samplevar(keep)
    tempname wt
    matrix `wt' = r(weights_by_period)
    display "Period ESS% expected=" %21x (4900/54) " observed=" %21x `wt'[1,7]
    assert `wt'[1,7] == 4900/54 & `wt'[2,9] == 1600/18
    assert r(min_period_ess_pct) == 4900/54 & r(min_period_arm_ess_pct) == 1600/18
    assert r(ess) == 98/9 & r(ess_pct) == 4900/54
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: longitudinal ESS (rc=`rc')"
}

**# The factor of 100 is part of the numerator, before the division
local ++tests
capture noisily {
    clear
    set obs 6
    generate byte t = mod(_n, 2)
    generate double w = _n <= 2
    quietly psdash weights t, wvar(w) truncate(1) generate(out)
    display "One-third ESS% expected=" %21x (200/6) " observed=" %21x r(ess_pct)
    assert r(ess) == 2 & r(ess_pct) == 200/6
    assert r(new_ess) == 2 & r(new_ess_pct) == 200/6
    assert r(ess_pct_treated) == 100/3 & r(ess_pct_control) == 100/3
    assert out == w
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: one-third ESS percentage (rc=`rc')"
}

**# Two of six observations exceed the weight cutoff and lie outside support
local ++tests
capture noisily {
    clear
    set obs 6
    generate byte t = mod(_n, 2)
    generate double w = cond(inlist(_n, 1, 6), 12, 1)
    generate byte period = 1
    generate byte keep = 1
    generate double ps = _n/10
    quietly psdash weights t, wvar(w)
    tempname pct ov
    scalar `pct' = r(pct_extreme)
    quietly _psdash_ltmle_diagnostics, treatment(t) period(period) ///
        psvar(ps) wvar(w) samplevar(keep)
    matrix `ov' = r(overlap_by_period)
    display "Expected=" %21x (200/6) " extreme=" %21x `pct' " outside=" %21x `ov'[1,12]
    assert `pct' == 200/6 & r(pct_extreme) == 200/6
    assert `ov'[1,12] == 200/6 & r(max_pct_outside) == 200/6
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: exact extreme and overlap percentages (rc=`rc')"
}

**# The weight percentile is a data value. Its last bit must survive the cap.
foreach method in trim truncate {
    local ++tests
    capture noisily {
        clear
        set obs 8
        generate byte t = mod(_n, 2)
        generate double w = cond(_n <= 6, 20 + 2^-48, 21)
        local cap "trim(50)"
        if "`method'" == "truncate" local cap "truncate(20.000000000000004)"
        quietly psdash weights t, wvar(w) `cap' generate(out)
        display "`method' expected=" %21x w[1] " observed=" %21x out[8]
        assert out == w[1]
        assert r(new_max) == w[1] & r(new_min) == w[1] & r(new_mean) == w[1]
    }
    local rc = _rc
    if `rc' {
        local ++fail
        display as error "FAIL: exact `method' cap (rc=`rc')"
    }
}

**# Longitudinal summaries retain the actual PS and weight extrema
local ++tests
capture noisily {
    clear
    set obs 12
    generate byte t = mod(_n, 2)
    generate byte period = _n > 6
    generate byte keep = 1
    generate double ps = .01 + 2^-59
    generate double w = 20 + 2^-48
    quietly _psdash_ltmle_diagnostics, treatment(t) period(period) ///
        psvar(ps) wvar(w) samplevar(keep)
    tempname ov wt
    matrix `ov' = r(overlap_by_period)
    matrix `wt' = r(weights_by_period)
    display "Expected=" %21x ps[1] " observed=" %21x `ov'[1,6]
    assert `ov'[1,6] == ps[1] & `ov'[1,7] == ps[1]
    assert `ov'[2,8] == ps[1] & `ov'[2,9] == ps[1]
    assert `wt'[1,5] == w[1] & `wt'[2,6] == w[1]
    assert r(max_wt) == w[1] & r(p99) == w[1] & r(mean_wt) == w[1]
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: longitudinal extrema (rc=`rc')"
}

**# A user cutoff equal to the weight must not count as an exceedance
local ++tests
capture noisily {
    clear
    set obs 12
    generate byte t = mod(_n, 2)
    generate double w = 20 + 2^-48
    quietly psdash weights t, wvar(w) extreme(10 20.000000000000004)
    display "Threshold=" %21x r(extreme_vhi) " count=" r(n_very_extreme)
    assert r(extreme_vhi) == w[1] & r(n_very_extreme) == 0
    assert r(n_extreme) == 12 & r(n_warnings) == 1
    quietly psdash weights t, wvar(w) extreme(10(10)20)
    assert r(n_very_extreme) == 12 & r(n_warnings) == 2
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: exact extreme() cutoff (rc=`rc')"
}

**# A supplied missing weight at a boundary is not a generated weight
local ++tests
capture noisily {
    clear
    set obs 12
    generate byte t = mod(_n, 2)
    generate double ps = cond(_n == 1, 1, .5)
    generate double w = cond(_n == 1, .a, 2)
    quietly psdash weights t ps, wvar(w)
    display "Supplied missing weight undefined=" r(n_wt_undefined)
    assert r(N) == 11 & r(n_ps_boundary) == 1
    assert r(n_wt_dropped) == 1 & r(n_wt_undefined) == 0
    assert strpos("`r(warnings)'", "missing weight") > 0
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: supplied weight exclusion count (rc=`rc')"
}

local pass = `tests' - `fail'
display "RESULT: test_review_weights tests=`tests' pass=`pass' fail=`fail' skip=0"
_psdash_qa_cleanup
log close
if `fail' exit 1
