*! test_qba_tables_review.do -- misclassification boundaries and failed simulations
*! Author: Timothy P Copeland, Karolinska Institutet
* Run from qba/qa with stata-mp -b do test_qba_tables_review.do
version 16.0
clear all
do "_qba_qa_common.do"
_qba_qa_bootstrap, isolated
local orig_plus `"`r(orig_plus)'"'
local orig_personal `"`r(orig_personal)'"'
local plusdir `"`r(plusdir)'"'
local personaldir `"`r(personaldir)'"'
local tests 0
local fail 0

**# A true zero is incompatible even if the decimal false-positive rate rounds down.
* An entirely unexposed stratum with Sp=.9 produces ten positives out of 100.
* The transpose exercises outcome correction and the second stratum separately.
foreach mode in simple probabilistic {
    foreach type in exposure outcome {
        local ++tests
        capture noisily {
            clear
            quietly set obs 1
            if "`type'" == "exposure" {
                local table "a(10) b(90) c(30) d(70) seca(.8) spca(.9)"
                local zero a
            }
            else {
                local table "a(30) b(10) c(70) d(90) seca(.8) spca(.95) spcb(.9)"
                local zero b
            }
            if "`mode'" == "simple" {
                qba_misclass, `table' type(`type')
                assert r(corrected_`zero') == 0
                assert missing(r(corrected)) & missing(r(ratio))
            }
            else {
                tempfile rejected
                capture noisily qba_misclass, `table' type(`type') reps(100) ///
                    saving("`rejected'", replace)
                local rc = _rc
                assert `rc' == 198
                assert !fileexists("`rejected'")
            }
        }
        if _rc {
            local ++fail
            display as error "FAIL: exact zero, `mode' `type'"
        }
        else display as result "PASS: exact zero, `mode' `type'"
    }
}

**# The two adjacent specificity values straddle the zero-cell boundary.
local ++tests
capture noisily {
    clear
    quietly set obs 1
    local table "a(10) b(90) c(30) d(70) seca(.8)"
    quietly qba_misclass, `table' spca(.8999999999999999)
    assert r(corrected_a) < 0 & missing(r(corrected))
    quietly qba_misclass, `table' spca(.9000000000000001)
    assert inrange(r(corrected_a), 1e-16, 1e-12)
    assert r(corrected) > 0 & !missing(r(corrected))
    quietly qba_misclass, `table' spca(.9000000000000001) reps(100)
    assert r(n_valid) == 100 & r(corrected) > 0 & !missing(r(corrected))
}
if _rc {
    local ++fail
    display as error "FAIL: adjacent specificity values"
}
else display as result "PASS: adjacent specificity values"

**# Perfect classification must preserve the smaller member of each pair.
* A margin of 1 + 1e-20 rounds to 1, so subtraction loses the entire cell.
foreach type in exposure outcome {
    local ++tests
    capture noisily {
        clear
        quietly set obs 1
        tempfile draws
        local table "a(1) b(1e-20) c(1e-20) d(1) seca(1) spca(1) type(`type')"
        quietly qba_misclass, `table'
        assert r(corrected_b) == 1e-20 & r(corrected_c) == 1e-20
        assert !missing(r(corrected)) & abs(r(corrected)/1e40 - 1) < 1e-14
        quietly qba_misclass, `table' reps(100) saving("`draws'", replace)
        assert r(n_valid) == 100 & !missing(r(corrected))
        use "`draws'", clear
        assert _N == 100
        assert b_corr == 1e-20 & c_corr == 1e-20
        assert !missing(corrected_or) & abs(corrected_or/1e40 - 1) < 1e-14
    }
    if _rc {
        local ++fail
        display as error "FAIL: tiny complementary cell, `type'"
    }
    else display as result "PASS: tiny complementary cell, `type'"
}

**# A perfect rate leaves the other rate as the determinant, even below one ulp.
* Per row, a single observed negative at perfect Se with Sp=1e-19
* represents 1e19 true negatives. Exchanging the labels swaps Se and Sp.
foreach perfect in sensitivity specificity {
    foreach rate in 1e-19 1e-15 {
        foreach mode in simple probabilistic {
            local ++tests
            capture noisily {
                clear
                quietly set obs 1
                if "`perfect'" == "sensitivity" {
                    local table "a(1e20) b(1) c(1e20) d(1) seca(1) spca(`rate') secb(1)"
                    local small "b d"
                    local large "a c"
                }
                else {
                    local table "a(1) b(1e20) c(1) d(1e20) seca(`rate') spca(1) spcb(1)"
                    local small "a c"
                    local large "b d"
                }
                if "`mode'" == "simple" {
                    quietly qba_misclass, `table'
                    foreach cell of local small {
                        assert !missing(r(corrected_`cell')) & abs(r(corrected_`cell') * `rate' - 1) < 1e-14
                    }
                    foreach cell of local large {
                        assert !missing(r(corrected_`cell')) & abs(r(corrected_`cell') / (1e20 - 1/`rate') - 1) < 1e-14
                    }
                }
                else {
                    tempfile draws
                    quietly qba_misclass, `table' reps(100) saving("`draws'", replace)
                    assert r(n_valid) == 100
                    use "`draws'", clear
                    assert _N == 100
                    foreach cell of local small {
                        assert !missing(`cell'_corr) & abs(`cell'_corr * `rate' - 1) < 1e-14
                    }
                    foreach cell of local large {
                        assert !missing(`cell'_corr) & abs(`cell'_corr / (1e20 - 1/`rate') - 1) < 1e-14
                    }
                }
            }
            if _rc {
                local ++fail
                display as error "FAIL: perfect `perfect', other rate `rate', `mode'"
            }
            else display as result "PASS: perfect `perfect', other rate `rate', `mode'"
        }
    }
}

**# A small exposed cell is sensitive to rounding the observed proportion.
* The entered Sp = 1 - 2^-53, so each observed negative accounts for
* 1/(2^53 - 1) false positives at perfect sensitivity.
foreach mode in simple probabilistic {
    local ++tests
    capture noisily {
        clear
        quietly set obs 1
        local table "a(2) b(1e16) c(1) d(1) seca(1) spca(.9999999999999999) secb(1) spcb(1)"
        if "`mode'" == "simple" {
            quietly qba_misclass, `table'
            assert !missing(r(corrected_a)) & abs(r(corrected_a) - (2 - 1e16/(2^53-1))) < 1e-14
        }
        else {
            tempfile draws
            quietly qba_misclass, `table' reps(100) saving("`draws'", replace)
            assert r(n_valid) == 100
            use "`draws'", clear
            assert _N == 100 & !missing(a_corr) & abs(a_corr - (2 - 1e16/(2^53-1))) < 1e-14
        }
    }
    if _rc {
        local ++fail
        display as error "FAIL: small positive cell, `mode'"
    }
    else display as result "PASS: small positive cell, `mode'"
}

**# A rounded margin can match the rate even though the residual is material.
* This checks both positive and negative cell equations with identical evidence.
foreach rate in sensitivity specificity {
    foreach mode in simple probabilistic {
        local ++tests
        capture noisily {
            clear
            quietly set obs 1
            if "`rate'" == "specificity" {
                local table "a(2) b(1.5e16) seca(1) spca(.9999999999999999)"
                local cell a
            }
            else {
                local table "a(1.5e16) b(2) seca(.9999999999999999) spca(1)"
                local cell b
            }
            local table "`table' c(1) d(1) secb(1) spcb(1)"
            if "`mode'" == "simple" {
                quietly qba_misclass, `table'
                assert abs(r(corrected_`cell') - (2 - 1.5e16/(2^53-1))) < 1e-14
            }
            else {
                tempfile draws
                quietly qba_misclass, `table' reps(100) saving("`draws'", replace)
                assert r(n_valid) == 100
                use "`draws'", clear
                assert _N == 100 & abs(`cell'_corr - (2 - 1.5e16/(2^53-1))) < 1e-14
            }
        }
        if _rc {
            local ++fail
            display as error "FAIL: rounded proportion, `rate' `mode'"
        }
        else display as result "PASS: rounded proportion, `rate' `mode'"
    }
}

**# Two equal risks give RR=1 even if the risk or the denominator cannot fit.
* The unequal cells exercise the scale as well as equality of the two risks.
foreach scale in underflow overflow unequal {
    if "`scale'" == "underflow" local table "a(1e-200) b(1e-200) c(1e200) d(1e200)"
    if "`scale'" == "overflow" local table "a(6e307) b(6e307) c(6e307) d(6e307)"
    if "`scale'" == "unequal" local table "a(2e-200) b(3e-200) c(4e200) d(5e200)"
    foreach cmd in misclass selection {
        if "`cmd'" == "misclass" local opts "seca(1) spca(1)"
        else local opts "sela(1) selb(1) selc(1) seld(1)"
        foreach mode in simple probabilistic {
            local ++tests
            capture noisily {
                clear
                quietly set obs 1
                local simulation ""
                if "`mode'" == "probabilistic" local simulation "reps(100)"
                quietly qba_`cmd', `table' `opts' measure(RR) `simulation'
                assert abs(r(observed) - cond("`scale'" == "unequal", 5/6, 1)) < 1e-12
                assert abs(r(corrected) - cond("`scale'" == "unequal", 5/6, 1)) < 1e-12
                if "`mode'" == "probabilistic" assert r(n_valid) == 100
            }
            if _rc {
                local ++fail
                display as error "FAIL: RR `scale', `cmd' `mode'"
            }
            else display as result "PASS: RR `scale', `cmd' `mode'"
        }
    }
}

**# Multiplying opposite corners can overflow or underflow despite a finite OR.
foreach scale in large small mixed subnormal {
    if "`scale'" == "large" local table "a(2e200) b(3e200) c(4e200) d(5e200)"
    if "`scale'" == "small" local table "a(2e-200) b(3e-200) c(4e-200) d(5e-200)"
    if "`scale'" == "mixed" local table "a(1e200) b(1e-120) c(1e180) d(1e110)"
    * The first row ratio is 1e-320 and loses several significant digits.
    if "`scale'" == "subnormal" local table "a(1e-120) b(1e200) c(1e110) d(1e300)"
    foreach cmd in misclass selection {
        if "`cmd'" == "misclass" local opts "seca(1) spca(1)"
        else local opts "sela(1) selb(1) selc(1) seld(1)"
        foreach mode in simple probabilistic {
            local ++tests
            capture noisily {
                clear
                quietly set obs 1
                tempname target
                scalar `target' = cond("`scale'" == "mixed", 1e250, 5/6)
                if "`scale'" == "subnormal" scalar `target' = 1e-130
                local simulation ""
                if "`mode'" == "probabilistic" local simulation "reps(100)"
                quietly qba_`cmd', `table' `opts' `simulation'
                assert !missing(r(observed), r(corrected))
                assert abs(r(observed)/`target' - 1) < 1e-12
                assert abs(r(corrected)/`target' - 1) < 1e-12
                if "`mode'" == "probabilistic" assert r(n_valid) == 100
            }
            if _rc {
                local ++fail
                display as error "FAIL: OR `scale', `cmd' `mode'"
            }
            else display as result "PASS: OR `scale', `cmd' `mode'"
        }
    }
}

**# Equal tiny selection probabilities preserve the odds ratio and bias factor.
local ++tests
capture noisily {
    clear
    quietly set obs 1
    quietly qba_selection, a(2) b(3) c(4) d(5) ///
        sela(1e-200) selb(1e-200) selc(1e-200) seld(1e-200)
    assert r(bias_factor) == 1
    assert !missing(r(corrected), r(ratio)) & abs(r(corrected) - 5/6) < 1e-12
    assert abs(r(ratio) - 1) < 1e-12
}
if _rc {
    local ++fail
    display as error "FAIL: tiny equal selection probabilities"
}
else display as result "PASS: tiny equal selection probabilities"

**# An exact zero and an unrepresentably small positive OR are distinct.
foreach status in zero underflow {
    local ++tests
    capture noisily {
        clear
        quietly set obs 1
        local opts "sela(1) selb(1) selc(1) seld(1)"
        if "`status'" == "zero" {
            local table "a(0) b(1e-200) c(1e-200) d(1)"
            quietly qba_selection, `table' `opts'
            assert r(observed) == 0 & r(corrected) == 0
            quietly qba_selection, `table' `opts' reps(100)
            assert r(n_valid) == 100 & r(corrected) == 0
        }
        else {
            local table "a(1e-200) b(1) c(1) d(1e-200)"
            quietly qba_selection, `table' `opts'
            assert missing(r(observed)) & missing(r(corrected))
            capture noisily qba_selection, `table' `opts' reps(100)
            local rc = _rc
            assert `rc' == 198
        }
    }
    if _rc {
        local ++fail
        display as error "FAIL: selection `status' versus numerical zero"
    }
    else display as result "PASS: selection `status' versus numerical zero"
}

**# Explicit sampling fractions are outcome-only, including explicit unity.
foreach fraction in fcase fctrl {
    local ++tests
    capture noisily {
        clear
        quietly set obs 1
        local table "a(10) b(20) c(30) d(40) seca(1) spca(1)"
        capture noisily qba_misclass, `table' type(exposure) `fraction'(1)
        local rc = _rc
        assert `rc' == 198
        quietly qba_misclass, `table' type(outcome) `fraction'(1)
        assert r(corrected_a) == 10 & r(corrected_d) == 40
    }
    if _rc {
        local ++fail
        display as error "FAIL: `fraction' applies to outcome only"
    }
    else display as result "PASS: `fraction' applies to outcome only"
}

**# Explicit census sampling still posts both fractions and the source table.
foreach mode in simple probabilistic {
    local ++tests
    capture noisily {
        clear
        quietly set obs 1
        local simulation ""
        if "`mode'" == "probabilistic" local simulation "reps(100)"
        quietly qba_misclass, a(10) b(20) c(30) d(40) seca(1) spca(1) ///
            type(outcome) fcase(1) `simulation'
        assert r(fcase) == 1 & r(fctrl) == 1
        assert r(adj_a) == 10 & r(adj_b) == 20 & r(adj_c) == 30 & r(adj_d) == 40
    }
    if _rc {
        local ++fail
        display as error "FAIL: census fractions, `mode'"
    }
    else display as result "PASS: census fractions, `mode'"
}

**# Total error requires whole sampled counts as well as a whole source table.
foreach sample in fractional inflated {
    local ++tests
    capture noisily {
        clear
        quietly set obs 1
        if "`sample'" == "fractional" local cell "a(10.000000001)"
        else local cell "a(10.5) fcase(.5)"
        local opts "b(20) c(30) d(40) seca(.9) spca(.95) type(outcome) reps(100) totalerror"
        capture noisily qba_misclass, `cell' `opts'
        local rc = _rc
        assert `rc' == 198
        * 7 / .07 is just shy of 100 in binary. Its source count is integral.
        quietly qba_misclass, a(7) b(14) c(30) d(40) fcase(.07) ///
            seca(1) spca(1) type(outcome) reps(100) totalerror seed(21)
        assert r(adj_a) == 100 & r(adj_b) == 200 & r(n_valid_te) == 100
    }
    if _rc {
        local ++fail
        display as error "FAIL: total-error `sample' input"
    }
    else display as result "PASS: total-error `sample' input"
}

**# Full or nearly full accuracy cannot invalidate a binomial allocation.
foreach pair in perfect sensitivity specificity near {
    local ++tests
    capture noisily {
        clear
        quietly set obs 1
        tempfile draws
        if "`pair'" == "perfect" local opts "seca(1) spca(1)"
        if "`pair'" == "sensitivity" local opts "seca(1) spca(.9)"
        if "`pair'" == "specificity" local opts "seca(.9) spca(1)"
        if "`pair'" == "near" local opts "seca(.9999999999) spca(.9999999999)"
        quietly qba_misclass, a(40) b(60) c(30) d(70) `opts' reps(200) ///
            totalerror seed(31) saving("`draws'", replace)
        assert r(n_valid_te) == 200 & r(n_valid) == 200
        assert !missing(r(te_lower), r(te_upper)) & r(te_lower) < r(te_upper)
        use "`draws'", clear
        assert _N == 200 & !missing(total_or, reclass_or, corrected_or)
        assert a_realloc + b_realloc == 100 & c_realloc + d_realloc == 100
        if "`pair'" == "perfect" {
            assert a_realloc == 40 & b_realloc == 60
            assert c_realloc == 30 & d_realloc == 70
            assert abs(reclass_or - 14/9) < 1e-14
        }
        if "`pair'" == "sensitivity" assert a_realloc <= 40 & c_realloc <= 30
        if "`pair'" == "specificity" assert a_realloc >= 40 & c_realloc >= 30
    }
    if _rc {
        local ++fail
        display as error "FAIL: total-error `pair' accuracy"
    }
    else display as result "PASS: total-error `pair' accuracy"
}

**# Plausible source populations can exceed the direct beta generator's range.
local ++tests
capture noisily {
    clear
    quietly set obs 1
    quietly qba_misclass, a(200000) b(300000) c(150000) d(350000) ///
        seca(.9) spca(.9) reps(200) totalerror seed(31)
    assert r(n_valid_te) == 200 & r(n_valid) == 200
    assert inrange(r(te_median), 1.77, 1.83)
    assert !missing(r(te_lower), r(te_upper)) & r(te_lower) < r(te_upper)
}
if _rc {
    local ++fail
    display as error "FAIL: large source population"
}
else display as result "PASS: large source population"

**# Rare events remain random in both tails, even outside rbinomial() limits.
* With n=10^9, p=10^-9 the expected number of rare events is one.
* Its SD is about one, so the mean tolerance is over five Monte Carlo SEs.
foreach tail in lower upper {
    local ++tests
    capture noisily {
        clear
        quietly set obs 5000
        set seed 794
        gen double ppv = cond("`tail'" == "lower", 1e-9, 1 - 1e-9)
        gen double omission = 0
        gen double measure = 1
        _qba_reallocate, positive(1000000000) negative(10) ppv(ppv) ///
            forate(omission) measure(measure) generate(allocated)
        if "`tail'" == "upper" quietly replace allocated = 1000000000 - allocated
        assert inrange(allocated, 0, 1000000000) & allocated == floor(allocated)
        quietly summarize allocated
        assert inrange(r(mean), .92, 1.08) & inrange(r(sd), .9, 1.1)
    }
    if _rc {
        local ++fail
        display as error "FAIL: `tail' binomial tail"
    }
    else display as result "PASS: `tail' binomial tail"
}

**# The inverse-CDF fallback must reject out-of-range trial counts.
local ++tests
capture noisily {
    clear
    quietly set obs 2
    gen double ppv = .5
    gen double omission = 0
    gen double measure = 1
    capture noisily _qba_reallocate, positive(1e18) negative(10) ppv(ppv) ///
        forate(omission) measure(measure) generate(allocated)
    local rc = _rc
    assert `rc' == 198
    assert ppv == .5 & omission == 0 & measure == 1
}
if _rc {
    local ++fail
    display as error "FAIL: unsupported binomial trial count"
}
else display as result "PASS: unsupported binomial trial count"

**# Output columns follow table order even when correction uses columns.
local ++tests
capture noisily {
    clear
    quietly set obs 1
    tempfile draws
    quietly qba_misclass, a(40) b(60) c(30) d(70) seca(1) spca(1) ///
        type(outcome) measure(RR) reps(100) totalerror seed(33) saving("`draws'", replace)
    use "`draws'", clear
    quietly ds
    local expected "se sp a_corr b_corr c_corr d_corr corrected_rr"
    local expected "`expected' a_realloc b_realloc c_realloc d_realloc reclass_rr total_rr random_rr"
    assert "`r(varlist)'" == "`expected'"
    assert a_realloc == 40 & b_realloc == 60 & c_realloc == 30 & d_realloc == 70
    assert a_corr == 40 & b_corr == 60 & c_corr == 30 & d_corr == 70
}
if _rc {
    local ++fail
    display as error "FAIL: total-error saved table order"
}
else display as result "PASS: total-error saved table order"

**# Near-singular inversion retains substantial counts on both sides.
local ++tests
capture noisily {
    clear
    local table "a(1) b(1.0000000000000002) c(1) d(1.0000000000000002)"
    local rates "seca(.5) spca(.5000000000000001)"
    quietly qba_misclass, `table' `rates'
    * The exact sum is 2 + 2^-52. Inversion swaps the two cell sizes.
    assert r(corrected_a) == 1 + c(epsdouble) & r(corrected_b) == 1
    assert r(corrected_c) == 1 + c(epsdouble) & r(corrected_d) == 1 & r(corrected) == 1
    foreach cmd in misclass multi {
        tempfile draws
        quietly qba_`cmd', `table' `rates' reps(100) saving("`draws'", replace)
        assert r(n_valid) == 100 & r(corrected) == 1
        use "`draws'", clear
        assert a_corr == 1 + c(epsdouble) & b_corr == 1 & c_corr == a_corr & d_corr == 1
    }
}
if _rc {
    local ++fail
    display as error "FAIL: identifiable near-singular inversion"
}
else display as result "PASS: identifiable near-singular inversion"

**# Near-singular inversion preserves each observed margin.
local ++tests
capture noisily {
    clear
    local table "a(7) b(1) c(21) d(3)"
    local rates "seca(.8750000000000001) spca(.12500000000000006)"
    quietly qba_misclass, `table' `rates'
    assert abs(r(corrected_a) - 8/3) < 1e-14 & abs(r(corrected_b) - 16/3) < 1e-14
    assert abs(r(corrected_c) - 8) < 1e-14 & abs(r(corrected_d) - 16) < 1e-14
    assert abs(r(corrected_a) + r(corrected_b) - 8) < 1e-14
    assert abs(r(corrected_c) + r(corrected_d) - 24) < 1e-14
    assert abs(r(corrected) - 1) < 1e-14
    foreach cmd in misclass multi {
        tempfile draws
        quietly qba_`cmd', `table' `rates' reps(100) saving("`draws'", replace)
        assert r(n_valid) == 100 & abs(r(corrected) - 1) < 1e-14
        use "`draws'", clear
        assert abs(a_corr - 8/3) < 1e-14 & abs(b_corr - 16/3) < 1e-14
        assert abs(c_corr - 8) < 1e-14 & abs(d_corr - 16) < 1e-14
        assert abs(a_corr + b_corr - 8) < 1e-14 & abs(c_corr + d_corr - 24) < 1e-14
    }
    local table "a(5) b(11) c(3) d(2)"
    local rates "seca(.31250000000000006) spca(.68750000000000011) secb(1) spcb(1)"
    quietly qba_misclass, `table' `rates'
    assert abs(r(corrected_a) - 32/3) < 1e-14 & abs(r(corrected_b) - 16/3) < 1e-14
    foreach cmd in misclass multi {
        tempfile draws
        quietly qba_`cmd', `table' `rates' reps(100) saving("`draws'", replace)
        assert r(n_valid) == 100 & abs(r(corrected) - 4/3) < 1e-14
        use "`draws'", clear
        assert abs(a_corr - 32/3) < 1e-14 & abs(b_corr - 16/3) < 1e-14
        assert abs(a_corr + b_corr - 16) < 1e-14
    }
}
if _rc {
    local ++fail
    display as error "FAIL: identifiable near-singular margins are conserved"
}
else display as result "PASS: identifiable near-singular margins are conserved"

**# Rounding in the products can shift counts even if their sum is exact.
local ++tests
capture noisily {
    clear
    * Exact binary inputs give a determinant of 2^-51. The numerator of
    * the exposed cell is 43/2^53. Both corrected cells are representable.
    local table "a(5) b(8) c(3) d(2)"
    local rates "seca(1.89d89d89d89daX-002) spca(1.3b13b13b13b17X-001) secb(1) spcb(1)"
    quietly qba_misclass, `table' `rates'
    assert r(corrected_a) == 10.75 & r(corrected_b) == 2.25
    assert abs(r(corrected) - 86/27) < 1e-14
    foreach cmd in misclass multi {
        tempfile draws
        quietly qba_`cmd', `table' `rates' reps(100) saving("`draws'", replace)
        assert r(n_valid) == 100
        use "`draws'", clear
        assert _N == 100 & a_corr == 10.75 & b_corr == 2.25
    }
}
if _rc {
    local ++fail
    display as error "FAIL: cancellation with a preserved margin"
}

**# Binary rescaling leaves the near-singular probabilities unchanged.
foreach power in 1.0000000000000X+3e8 1.0000000000000X-3e8 {
    local ++tests
    capture noisily {
        clear
        local a : display %21x 5 * (`power')
        local b : display %21x 8 * (`power')
        local table "a(`a') b(`b') c(3) d(2)"
        local rates "seca(1.89d89d89d89daX-002) spca(1.3b13b13b13b17X-001) secb(1) spcb(1)"
        quietly qba_misclass, `table' `rates'
        assert r(corrected_a) / (`power') == 10.75 & r(corrected_b) / (`power') == 2.25
        tempfile draws
        quietly qba_multi, `table' `rates' reps(100) saving("`draws'", replace)
        assert r(n_valid) == 100
        use "`draws'", clear
        assert _N == 100 & a_corr / (`power') == 10.75 & b_corr / (`power') == 2.25
    }
    if _rc {
        local ++fail
        display as error "FAIL: near-singular binary scale `power'"
    }
}

**# A half-rate row has an exact difference even near singularity.
foreach reverse in 0 1 {
    local ++tests
    capture noisily {
        clear
        local table "a(50.000001) b(49.999999) c(50.000001) d(49.999999)"
        local rates "seca(.50000001) spca(.5)"
        if `reverse' {
            local table "a(49.999999) b(50.000001) c(49.999999) d(50.000001)"
            local rates "seca(.5) spca(.50000001)"
        }
        tempname large
        scalar `large' = (50.000001 - 49.999999) / (2 * (.50000001 - .5))
        quietly qba_misclass, `table' `rates'
        assert abs(r(corrected_a) + r(corrected_b) - 100) < 1e-12
        assert abs(cond(`reverse', r(corrected_b), r(corrected_a)) - `large') < 1e-12
        foreach cmd in misclass multi {
            tempfile draws
            quietly qba_`cmd', `table' `rates' reps(100) saving("`draws'", replace)
            assert r(n_valid) == 100
            use "`draws'", clear
            assert _N == 100 & abs(a_corr + b_corr - 100) < 1e-12
            assert abs(cond(`reverse', b_corr, a_corr) - `large') < 1e-12
        }
    }
    if _rc {
        local ++fail
        display as error "FAIL: near-singular half-rate correction, reverse=`reverse'"
    }
}

**# Exactly representable integer counts are preserved at the total-error limit.
local ++tests
capture noisily {
    clear
    tempfile draws
    quietly qba_misclass, a(9007199254740991) b(1) c(30) d(60) seca(1) spca(1) ///
        reps(100) totalerror seed(33) saving("`draws'", replace)
    assert r(n_valid) == 100 & r(n_valid_te) == 100
    use "`draws'", clear
    assert a_corr == 9007199254740991 & a_realloc == 9007199254740991
    assert b_corr == 1 & b_realloc == 1 & a_realloc + b_realloc == 2^53
    assert !missing(reclass_or) & abs(reclass_or / (2 * 9007199254740991) - 1) < 1e-13
}
if _rc {
    local ++fail
    display as error "FAIL: integer reallocation at the 2^53 stratum limit"
}
else display as result "PASS: integer reallocation at the 2^53 stratum limit"

**# Invalid requests must preserve the caller's data and random stream.
foreach cmd in misclass selection {
    if "`cmd'" == "misclass" {
        local opts "seca(.9) spca(.95)"
        local dists `"dist_se("uniform .8 .9") dist_sp("bad 1")"'
    }
    else {
        local opts "sela(.9) selb(.8) selc(.7) seld(.6)"
        local dists `"dist_sela("uniform .8 .9") dist_selb("bad 1")"'
    }
    foreach path in early late {
        local ++tests
        capture noisily {
            clear
            quietly set obs 3
            gen double _result = 5 * _n
            set seed 7933
            local before `c(rngstate)'
            if "`path'" == "early" local invalid "reps(99) seed(42)"
            else local invalid `"reps(100) `dists'"'
            capture noisily qba_`cmd', a(10) b(20) c(30) d(40) `opts' `invalid'
            local rc = _rc
            assert `rc' == 198
            assert _N == 3 & _result == 5 * _n
            assert "`before'" == "`c(rngstate)'"
        }
        if _rc {
            local ++fail
            display as error "FAIL: `cmd' `path' error changed caller state"
        }
        else display as result "PASS: `cmd' `path' error preserved caller state"
    }
}

_qba_qa_restore_isolation, origplus("`orig_plus'") origpersonal("`orig_personal'") ///
    plusdir("`plusdir'") personaldir("`personaldir'") uninstall
local pass = `tests' - `fail'
display "RESULT: test_qba_tables_review tests=`tests' pass=`pass' fail=`fail'"
if `fail' exit 1
