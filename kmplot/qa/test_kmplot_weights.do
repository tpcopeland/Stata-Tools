* test_kmplot_weights.do
* Weighted Kaplan-Meier risk sets and the first crossing of one half
* Author: Timothy P Copeland, Karolinska Institutet
* Created: 2026-12-15

clear all
version 16.0
set varabbrev off
set linesize 255
quietly do "_kmplot_qa_common.do"
quietly do "_kmplot_qa_cifsupport.do"
_kmplot_qa_bootstrap
_kmqa_init

**# Two jumps leave survival strictly above one half
* One failure and one censor leave 29,999,999 at risk at the second jump.
* S(2) = (30000000/30000001) * (15000000/29999999)
*      = 1/2 + 1/(2*(30000000^2 - 1)). No more failures occur.
foreach scale in survival failure {
    local mode = cond("`scale'" == "survival", "", "failure")
    capture noisily {
        clear
        quietly set obs 4
        generate byte t = max(_n - 1, 1)
        generate byte d = mod(_n, 2)
        generate long w = cond(_n <= 2, 1, cond(_n == 3, 14999999, 15000000))
        quietly stset t [fw=w], failure(d)
        * expect: EXACT
        kmplot, median `mode' landmark(2 3) nodraw
        tempname L M
        matrix `L' = r(landmarks)
        matrix `M' = r(medians)
        display "Second jump = " %24.17g `L'[1,3] ", median = " r(median_1)
        assert missing(r(median_1)) & missing(`M'[1,2])
        assert !missing(`L'[1,3]) & `L'[2,3] == `L'[1,3]
        assert cond("`mode'" == "", `L'[1,3] > .5, `L'[1,3] < .5)
        assert abs(abs(`L'[1,3] - .5) - 1/(2*(30000000^2 - 1))) <= c(epsdouble)
    }
    _kmqa_record, name("Two count-weighted jumps stop short of the median (`scale')") rc(`=_rc')
}

**# Weight type alone cannot move an exact half
* Each failure removes one of the original 10,000 people, with no censoring
* until the final 5,000. The plateau starts at t=5,000 under either weight.
foreach wt in iw pw {
    foreach scale in survival failure {
        local mode = cond("`scale'" == "survival", "", "failure")
        capture noisily {
            clear
            quietly set obs 10000
            generate int t = _n
            generate byte d = t <= 5000
            generate double w = 1
            quietly stset t [`wt'=w], failure(d)
            * expect: INVARIANT
            kmplot, median `mode' landmark(4999 5000) nodraw
            tempname L M
            matrix `L' = r(landmarks)
            matrix `M' = r(medians)
            display "Unit `wt' at 5000 = " %24.17g `L'[2,3] ", median = " r(median_1)
            assert r(median_1) == 5000 & `M'[1,2] == 5000
            assert abs(`L'[1,3] - cond("`mode'" == "", .5001, .4999)) < 1e-12
            assert abs(`L'[2,3] - .5) < 1e-12
        }
        _kmqa_record, name("An exact half after 5000 unit `wt' failures (`scale')") rc(`=_rc')
    }
}

**# A large weight that has left the risk set
* The first record is censored. At t=2 only two unit weights remain,
* one failing. Greenwood's variance for this single jump is .5^2/(2*1).
foreach wt in iw pw {
    foreach scale in survival failure {
        local mode = cond("`scale'" == "survival", "", "failure")
        capture noisily {
            clear
            quietly set obs 3
            generate byte t = _n
            generate byte d = t == 2
            generate double w = cond(t == 1, 1e20, 1)
            quietly stset t [`wt'=w], failure(d)
            tempfile curve
            * expect: EXACT
            kmplot, median `mode' landmark(1 2 3) saving("`curve'") nodraw
            tempname L M
            matrix `L' = r(landmarks)
            matrix `M' = r(medians)
            display "After large `wt' censor = " %24.17g `L'[2,3] ", median = " r(median_1)
            assert `L'[1,3] == ("`mode'" == "")
            assert `L'[2,3] == .5 & `L'[3,3] == .5
            assert r(median_1) == 2 & `M'[1,2] == 2
            use "`curve'", clear
            assert _N == 4
            isid time
            assert inlist(time, 0, 1, 2, 3)
            assert estimate == cond(time < 2, "`mode'" == "", .5)
            if "`wt'" == "iw" {
                assert abs(se - sqrt(1/8)) < 1e-12 if time >= 2
            }
            else assert missing(se)
        }
        _kmqa_record, name("Two survivors at risk after a large `wt' censor (`scale')") rc(`=_rc')
    }
}

**# A small failure probability can be representable when survival rounds to 1
capture noisily {
    clear
    quietly set obs 2
    generate byte t = _n
    generate double w = cond(t == 1, 1, 1e20)
    quietly stset t [pw=w], failure(t==1)
    kmplot, failure landmark(1 2) nodraw
    tempname L
    matrix `L' = r(landmarks)
    assert abs(`L'[1,3] / 1e-20 - 1) < 1e-14 & `L'[1,3] == `L'[2,3]
}
_kmqa_record, name("Rare weighted failure retains a positive probability") rc(`=_rc')

**# Different group-constant weights must not move either median
capture noisily {
    clear
    quietly set obs 20000
    generate byte arm = (_n > 10000) + 1
    generate int t = mod(_n - 1, 10000) + 1
    generate double w = cond(arm == 1, .7, 1e20)
    generate byte d = t <= 5000
    quietly stset t [iw=w], failure(d)
    tempfile curve
    kmplot, by(arm) median landmark(5000) nodraw saving("`curve'")
    tempname L
    matrix `L' = r(landmarks)
    assert r(median_1) == 5000 & r(median_2) == 5000
    assert `L'[1,3] == .5 & `L'[2,3] == .5
    use "`curve'", clear
    quietly count if time == 5000
    assert r(N) == 2
    assert abs(se / (.005/sqrt(cond(group == 1, .7, 1e20))) - 1) < 1e-12 if time == 5000
}
_kmqa_record, name("Constant weights cancel in survival and scale Greenwood by group") rc(`=_rc')

**# Two copies of the same pattern have exactly equal total weight
foreach n in 100 10000 {
    capture noisily {
        clear
        quietly set obs `n'
        quietly generate int t = _n
        quietly generate byte d = t <= `n'/2
        quietly generate double w = .1 + .1*mod(t,2)
        foreach spec in 1 2 {
            if `spec' == 2 quietly replace w = .3 + .1*mod(t,10)
            quietly stset t [pw=w], failure(d)
            kmplot, median landmark(`=`n'/2') nodraw
            tempname L
            matrix `L' = r(landmarks)
            assert `L'[1,3] == .5 & r(median_1) == `n'/2
        }
    }
    _kmqa_record, name("Matched fractional weight patterns among `n' subjects") rc(`=_rc')
}

**# A nonzero standard error can have an unrepresentably small square
foreach mode in "" "compete(0)" {
    capture noisily {
        clear
        quietly set obs 3
        generate byte t = _n
        generate byte d = t <= 2
        generate double w = cond(t == 1, 1, 1e170)
        quietly stset t [fw=w], failure(d)
        tempfile curve
        kmplot, `mode' saving("`curve'") nodraw
        use "`curve'", clear
        assert _N == 4
        isid time
        assert abs(se / 5e-171 - 1) < 1e-13 if time == 1
        assert abs(se / sqrt(.125/1e170) - 1) < 1e-13 if time >= 2
    }
    _kmqa_record, name("Tiny initial variance preserves both SEs `mode'") rc(`=_rc')
}

**# A representable failure probability can be below one ulp of survival
foreach tr in loglog log plain {
    capture noisily {
        clear
        quietly set obs 2
        generate byte t = _n
        generate double w = cond(t == 1, 1, 1e20)
        quietly stset t [fw=w], failure(t==1)
        tempfile curve
        kmplot, failure ci citransform(`tr') level(95) landmark(0 1 2) ///
            saving("`curve'") nodraw
        tempname L
        matrix `L' = r(landmarks)
        assert `L'[1,3] == 0 & missing(`L'[1,4]) & missing(`L'[1,5])
        * At p=1e-20 the O(p^2) terms are smaller than a double ulp.
        * The log-log bounds are p*exp(+/-z), log and plain p*(1+/-z).
        local z = invnormal(.975)
        local lo = cond("`tr'" == "loglog", exp(-`z'), 0)
        local hi = cond("`tr'" == "loglog", exp(`z'), 1 + `z')
        assert abs(`L'[2,4] / 1e-20 - `lo') < 1e-12
        assert abs(`L'[2,5] / 1e-20 - `hi') < 1e-12
        use "`curve'", clear
        assert _N == 3
        assert lower == `L'[2,4] & upper == `L'[2,5] if !anchor
        assert abs(estimate/1e-20 - 1) < 1e-14 & abs(se/1e-20 - 1) < 1e-14 if !anchor
    }
    _kmqa_record, name("Rare weighted failure keeps `tr' confidence limits") rc(`=_rc')
}

**# Very small importance counts put the transformed interval beyond exp()'s range
foreach mode in "" "failure" {
    foreach tr in loglog log {
        capture noisily {
            clear
            quietly set obs 2
            generate byte t = _n
            generate double w = 1e-8
            foreach other in 1 1e-8 {
                quietly replace w = `other' in 2
                quietly stset t [iw=w], failure(t==1)
                kmplot, `mode' ci citransform(`tr') level(95) landmark(1) nodraw
                tempname L
                matrix `L' = r(landmarks)
                * log-log spans the whole scale. On the log scale only the
                * equal-weight case spans it, the other upper S clips at 1.
                assert !missing(`L'[1,4], `L'[1,5])
                if "`tr'" == "loglog" | `other' == 1e-8 {
                    assert `L'[1,4] == 0 & `L'[1,5] == 1
                }
                else {
                    assert `L'[1,4] <= `L'[1,3] & `L'[1,3] <= `L'[1,5]
                    assert cond("`mode'" == "", `L'[1,5] == 1, `L'[1,4] == 0)
                }
            }
        }
        _kmqa_record, name("Finite endpoints for wide `tr' intervals `mode'") rc(`=_rc')
    }
}

**# A survival value rounded to one still has a nonzero failure mass
foreach tr in loglog log plain {
    capture noisily {
        clear
        quietly set obs 2
        generate byte t = _n
        generate double w = cond(t == 1, 1e-20, 1)
        quietly stset t [iw=w], failure(t==1)
        tempname S F
        kmplot, ci citransform(`tr') level(95) landmark(0 1) nodraw
        matrix `S' = r(landmarks)
        assert `S'[1,3] == 1 & missing(`S'[1,4]) & missing(`S'[1,5])
        assert `S'[2,3] == 1 & `S'[2,5] == 1
        local low = cond("`tr'" == "loglog", 0, 1 - invnormal(.975)*1e-10)
        assert abs(`S'[2,4] - `low') < 2e-16
        kmplot, failure ci citransform(`tr') level(95) landmark(0 1) nodraw
        matrix `F' = r(landmarks)
        assert abs(`S'[2,4] - (1 - `F'[2,5])) < 2e-16 & `S'[2,5] == 1 - `F'[2,4]
    }
    _kmqa_record, name("Survival rounded to one keeps `tr' limits after failure") rc(`=_rc')
}

_kmqa_finish, suite("test_kmplot_weights")
