*! test_qba_multi_review.do -- inverse boundaries, distribution inputs and warnings
*! Author: Timothy P Copeland, Karolinska Institutet
version 16.0
clear all
do _qba_qa_common.do
_qba_qa_root
adopath ++ "`r(pkg_dir)'"
local tests 0
local fail 0
local cells "a(10) b(90) c(30) d(70)"
local sel "sela(1) selb(1) selc(1) seld(1)"
local mc "seca(.8) spca(.9)"

**# A zero reconstructed count invalidates the entire replicate
foreach axis in exposure outcome {
    local ++tests
    capture noisily {
        clear
        set obs 1
        gen double marker = 37
        local table "`cells'"
        if "`axis'" == "outcome" local table "a(10) b(30) c(90) d(70)"
        capture noisily qba_multi, `table' `mc' mctype(`axis') reps(100)
        assert _rc == 198
        assert _N == 1 & marker == 37
        * Strictly above the boundary must remain valid.
        quietly qba_multi, `table' seca(.8) spca(.9000000000000001) mctype(`axis') reps(100)
        assert r(n_valid) == 100 & inrange(r(corrected), 1e-18, 1e-12)
    }
    if _rc {
        local ++fail
        display as error "FAIL: exact `axis' boundary"
    }
}

**# Inverse correction retains tiny cells with perfect classification
local ++tests
capture noisily {
    clear
    tempfile draws
    quietly qba_multi, a(1) b(1e-20) c(2) d(1e-20) seca(1) spca(1) ///
        reps(100) saving("`draws'", replace)
    assert r(n_valid) == 100 & r(corrected) == .5
    use "`draws'", clear
    assert _N == 100 & b_corr == 1e-20 & d_corr == 1e-20 & corrected_or == .5
}
if _rc {
    local ++fail
    display as error "FAIL: identity correction"
}

**# A perfect rate leaves the opposite rate as the determinant.
* The first pair contains .9 true positives and .1 true negatives.
foreach sp in 1e-15 1e-19 {
    local ++tests
    capture noisily {
        clear
        tempfile draws
        local observed = `sp' / 10
        quietly qba_multi, a(1) b(`observed') c(1) d(1) seca(1) spca(`sp') ///
            secb(1) spcb(1) measure(RR) reps(100) saving("`draws'", replace)
        assert r(n_valid) == 100
        assert abs(r(corrected) - (.9/1.9)/(.1/1.1)) < 1e-13
        use "`draws'", clear
        assert _N == 100 & abs(a_corr - .9) < 1e-14 & abs(b_corr - .1) < 1e-14
        assert abs(a_corr + b_corr - 1) < 1e-14
    }
    if _rc {
        local ++fail
        display as error "FAIL: specificity `sp' at perfect sensitivity"
    }
}

**# A margin dominated by one cell must retain the other cell's information
local ++tests
capture noisily {
    clear
    tempfile draws
    quietly qba_multi, a(2) b(1e16) c(1) d(1) seca(1) spca(.9999999999999999) ///
        secb(1) spcb(1) reps(100) saving("`draws'", replace)
    assert r(n_valid) == 100
    use "`draws'", clear
    * The immediately preceding double below one differs by exactly 2^-53.
    assert abs(a_corr - (2 - 1e16 * 2^(-53) / (1 - 2^(-53)))) < 1e-14
}
if _rc {
    local ++fail
    display as error "FAIL: imbalanced pair at nearly perfect specificity"
}

**# Equality after rounding a proportion can hide a nonzero small cell.
foreach cell in a b {
    local ++tests
    capture noisily {
        clear
        tempfile draws
        local pair "a(2) b(1.5e16) seca(1) spca(.9999999999999999)"
        if "`cell'" == "b" local pair "a(1.5e16) b(2) seca(.9999999999999999) spca(1)"
        quietly qba_multi, `pair' c(1) d(1) secb(1) spcb(1) reps(100) saving("`draws'", replace)
        assert r(n_valid) == 100
        use "`draws'", clear
        assert abs(`cell'_corr - (2 - 1.5e16 * 2^(-53) / (1 - 2^(-53)))) < 1e-14
    }
    if _rc {
        local ++fail
        display as error "FAIL: false zero in cell `cell'"
    }
}

**# Equal groups have risk ratio one even when risks or margins do not fit.
foreach scale in tiny huge {
    local ++tests
    capture noisily {
        clear
        local table "a(1e-200) b(1e-200) c(1e200) d(1e200)"
        if "`scale'" == "huge" local table "a(6e307) b(6e307) c(6e307) d(6e307)"
        quietly qba_multi, `table' `sel' measure(RR) reps(100)
        assert r(n_valid) == 100 & r(observed) == 1 & r(corrected) == 1
    }
    if _rc {
        local ++fail
        display as error "FAIL: RR at `scale' scale"
    }
}

**# Table scaling cannot change odds. The individual cross-products need not fit.
foreach scale in 1e200 1e-200 {
    local ++tests
    capture noisily {
        clear
        set obs 1
        quietly qba_multi, a(`scale') b(`scale') c(`scale') d(`scale') ///
            sela(.5) selb(1) selc(1) seld(1) reps(100)
        assert r(n_valid) == 100 & r(observed) == 1
        assert abs(r(corrected) - 2) < 1e-12
    }
    if _rc {
        local ++fail
        display as error "FAIL: OR at cell scale `scale'"
    }
}

**# At p1=1 and p0=0 the bias factor equals RR, even far below machine epsilon
foreach opt in rrcd rrud {
    local ++tests
    capture noisily {
        clear
        quietly qba_multi, a(2) b(1) c(1) d(1) p1(1) p0(0) `opt'(1e-20) reps(100)
        assert r(n_valid) == 100 & r(corrected) == 2e20
        assert r(ci_lower) == 2e20 & r(ci_upper) == 2e20
    }
    if _rc {
        local ++fail
        display as error "FAIL: `opt' at full prevalence"
    }
}

**# Missing is never a distribution parameter, including extended missings
_qba_require_distributions
foreach dist in "constant ." "beta 1 .a" "logit-normal .z 2" ///
    "uniform .1 ." "triangular .2 .3 ." "trapezoidal .2 .3 .4 ." {
    local ++tests
    capture noisily {
        capture noisily _qba_parse_dist, dist("`dist'")
        assert _rc == 198
        _qba_parse_dist, dist("constant .9")
        assert "`r(dtype)'" == "constant" & "`r(params)'" == ".9"
    }
    if _rc {
        local ++fail
        display as error "FAIL: missing parameter in `dist'"
    }
}

**# Valid large beta shapes outside the direct generator's domain
local ++tests
capture noisily {
    clear
    set obs 500
    set seed 37
    _qba_draw_one, dist("beta 150000 350000") gen(value) n(500)
    assert inrange(value, .29, .31)
    quietly summarize value
    assert abs(r(mean) - .3) < .0002
    assert inrange(r(sd), .0005, .0008)
}
if _rc {
    local ++fail
    display as error "FAIL: large beta shapes"
}

**# Triangular quantiles at 1/8, 1/2 and 7/8 are 1.5, 2 and 2.5
* on [1,3] with mode 2. A zero-width plateau has the same quantiles.
foreach power in -200 200 {
    foreach shape in triangular trapezoidal {
        local ++tests
        capture noisily {
            clear
            set obs 3
            generate double u = .5 + (_n - 2) * .375
            local peak "2e`power'"
            if "`shape'" == "trapezoidal" local peak "`peak' `peak'"
            _qba_draw_one, dist("`shape' 1e`power' `peak' 3e`power'") gen(q) n(3) u(u)
            assert abs(q / 1e`power' - (1 + _n/2)) < 1e-12
        }
        if _rc {
            local ++fail
            display as error "FAIL: `shape' quantiles at scale 1e`power'"
        }
    }
}

**# Opposite endpoints can span more than one double.
foreach spec in "uniform -8e307 8e307" "triangular -8e307 0 8e307" ///
    "trapezoidal -8e307 -4e307 4e307 8e307" {
    local ++tests
    capture noisily {
        clear
        set obs 3
        generate double u = (_n - 1) / 2
        _qba_draw_one, dist("`spec'") gen(q) n(3) u(u)
        assert abs(q / 8e307 - (_n - 2)) < 1e-12
    }
    if _rc {
        local ++fail
        display as error "FAIL: `spec' endpoints and median"
    }
}

**# Mixed scales must not erase the smaller endpoint of an inverse CDF.
foreach spec in "uniform 1e-200 1e200" "triangular 1e-200 1 1e200" ///
    "trapezoidal 1e-200 1 2 1e200" "uniform -8e307 1" {
    local ++tests
    capture noisily {
        clear
        set obs 2
        generate double u = _n - 1
        _qba_draw_one, dist("`spec'") gen(q) n(2) u(u)
        assert q[1] == `: word 2 of `spec'' & q[2] == `: word `: word count `spec'' of `spec''
    }
    if _rc {
        local ++fail
        display as error "FAIL: `spec' mixed-scale endpoints"
    }
}

**# An unquoted extra option must never become part of a different target path
local ++tests
capture noisily {
    tempfile target
    capture noisily _qba_parse_saving, saving(`target', append, replace)
    assert _rc == 198
    _qba_parse_saving, saving("`target', append", replace)
    assert "`r(filename)'" == "`target', append" & "`r(replace)'" == "replace"
}
if _rc {
    local ++fail
    display as error "FAIL: ambiguous unquoted saving options"
}

**# Construct 501 invalid draws in 2504 (20.008%), displayed as 20.0%
* Derive the exact cutoff from the independent uniform stream.
clear
set obs 2504
set seed 187
generate double u = runiform()
sort u
local limit : display %21.16g 2 / (u[2003] + u[2004])
local selection "`cells' `sel' dist_sela(uniform 0 `limit')"
local multi "`selection'"
local confound "estimate(2) p1(.8) p0(.2) rrcd(2) dist_p1(uniform 0 `limit')"
* Same cutoff on the transformed [.8, upper] scale, with no impossible cells.
local top : display %21.16g .8 + .2 * `limit'
local misclass "a(20) b(80) c(30) d(70) seca(.9) spca(1) dist_se(uniform .8 `top')"
foreach cmd in misclass selection confound multi {
    local ++tests
    tempfile warning
    capture noisily {
        log using "`warning'", text replace name(_qba_threshold)
        noisily qba_`cmd', ``cmd'' reps(2504) seed(187)
        assert r(n_valid) == 2003
        log close _qba_threshold
        _qba_qa_assert_file_contains using "`warning'", pattern("Warning:")
    }
    local rc = _rc
    capture log close _qba_threshold
    if `rc' {
        local ++fail
        display as error "FAIL: `cmd' invalid percentage warning"
    }
}

**# A positive measure outside double precision is never a genuine zero.
local ++tests
capture noisily {
    capture noisily qba_multi, a(1e-200) b(1) c(1) d(1) ///
        p1(0) p0(1) rrcd(1e-200) reps(100)
    assert _rc == 198
    quietly qba_multi, a(0) b(1) c(1) d(1) p1(0) p0(1) rrcd(1e-200) reps(100)
    assert r(n_valid) == 100 & r(corrected) == 0
}
if _rc {
    local ++fail
    display as error "FAIL: confounding underflow must not count as a structural zero"
}

**# A positive subnormal default can give a representable corrected measure.
local ++tests
capture noisily {
    quietly qba_multi, a(1e-200) b(1) c(1) d(1) p1(1) p0(0) rrcd(1e-309) reps(100)
    assert r(n_valid) == 100 & r(n_draw_invalid) == 0
    assert !missing(r(corrected)) & abs(r(corrected) / 1e109 - 1) < 1e-13
}
if _rc {
    local ++fail
    display as error "FAIL: subnormal default confounder risk ratio"
}

**# A bias factor can overflow while the corrected result is still representable.
local ++tests
capture noisily {
    quietly qba_multi, a(1e200) b(1) c(1) d(1) p1(0) p0(1) ///
        rrcd(1) dist_rr(constant 1e-309) reps(100)
    assert r(n_valid) == 100 & r(n_draw_invalid) == 0
    assert !missing(r(corrected)) & abs(r(corrected) / 1e-109 - 1) < 1e-13
    quietly qba_multi, a(0) b(1) c(1) d(1) p1(0) p0(1) ///
        rrcd(1) dist_rr(constant 1e-309) reps(100)
    assert r(n_valid) == 100 & r(corrected) == 0
    quietly qba_multi, a(1e200) b(1) c(1) d(1) p1(.7) p0(1) ///
        rrcd(1) dist_rr(constant 5e-324) reps(100)
    assert r(n_valid) == 100 & !missing(r(corrected))
    assert abs(r(corrected) / 1.6468854861374885e-123 - 1) < 1e-12
    quietly qba_multi, a(1e-250) b(1) c(1) d(1) p1(1) p0(.7) ///
        rrcd(1) dist_rr(constant 5e-324) reps(100)
    assert r(n_valid) == 100 & !missing(r(corrected))
    assert abs(r(corrected) / 6.072067599219319e72 - 1) < 1e-12
}
if _rc {
    local ++fail
    display as error "FAIL: intermediate confounding bias-factor overflow"
}

**# The logit-normal inverse retains both endpoints and a representable tail.
local ++tests
capture noisily {
    clear
    set obs 3
    generate double u = (_n - 1) / 2
    _qba_draw_one, dist("logit-normal -710 1") gen(q) n(3) u(u)
    assert q[1] == 0 & q[3] == 1
    assert !missing(q[2]) & abs(q[2] / 4.47628622567513e-309 - 1) < 1e-13
}
if _rc {
    local ++fail
    display as error "FAIL: logit-normal quantiles on the closed inverse-CDF domain"
}

display "RESULT: test_qba_multi_review tests=`tests' pass=`=`tests'-`fail'' fail=`fail'"
if `fail' exit 1
