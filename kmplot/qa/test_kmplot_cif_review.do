* test_kmplot_cif_review.do
* kmplot compete(): regressions for the 2026-11-30 package review, findings
* 1, 4 and 6 (terminal events, weighted risk sets, the endpoint standard error)
* Author: Timothy P Copeland, Karolinska Institutet
* Created: 2026-11-30
*
* Every expected value is worked out by hand in the comment above its block
* from the Aalen-Johansen form of Coviello and Boggess (2004, 104):
*   F(t) = sum_{t_j <= t} S(t_{j-1}) d1_j / n_j, n_j the weight with
*   _t0 < t_j <= _t, S the all-cause Kaplan-Meier.
* The competing event and the failure of interest both end follow-up (p. 103),
* so the cumulative incidence is of a subject's first event.
*
*   T1  a competing event, a gap, then a failure of interest: 459
*   T2  a second failure of interest under exit(time .): 459
*   T3  legal inverses: a gap before the first event, contiguous id() splits
*       ending in the event, the single-failure stset of T2's data
*   T4  a huge weight on a future entrant cannot erase an earlier failure
*       (weights 1 .. 1e100), and a huge weight on a past exit cannot either
*   T5  brute-force risk-set oracle: delayed entry, gaps, id() splits, two
*       groups, unequal pweights, exits tying entries
*   T6  nonpositive or too-small weighted risk set (negative iweights): 459,
*       including the fixtures the released code ran at rc 0
*   T7  saved se at cumulative incidence 1 is missing, asserted apart from
*       lower and upper; F = 0.5 with all-cause survival 0 keeps its se

clear all
version 16.0
set varabbrev off
local qa_dir "`c(pwd)'"
quietly do "`qa_dir'/_kmplot_qa_common.do"
quietly do "`qa_dir'/_kmplot_qa_cifsupport.do"
_kmplot_qa_bootstrap
_kmqa_init

* The code under test is the package this suite sits in: the copies Stata
* resolves are byte-identical to the package directory's.
local pkg_dir = regexr("`qa_dir'", "/qa$", "")
discard
foreach f in kmplot.ado _kmplot_cif.ado {
    quietly findfile `f'
    local fn "`r(fn)'"
    display as text "`f' resolves to `fn'"
    quietly checksum "`fn'"
    local ck = r(checksum)
    quietly checksum "`pkg_dir'/`f'"
    assert r(checksum) == `ck'
}

tempfile sv

**## T1 competing event, then a gap, then a failure of interest: 459
* id 1 leaves at t = 1 by the competing event; its record (2, 3] would add a
* failure of interest to a subject who already had a first event.  The
* released 1.0.2 returned 0 and 0.25 at t = 1, 3 (0 and 0 is the truth).
capture noisily {
    clear
    input id start stop cause
    1 0 1 2
    1 2 3 1
    2 0 4 0
    end
    quietly stset stop, time0(start) id(id) failure(cause == 1)
    _kmqa_expect, rc(459) cmd(kmplot, compete(cause == 2) landmark(1 3) nodraw name(t1, replace)) ///
        text("further follow-up" "competing event must end follow-up")
    * contiguous continuation is refused as before
    quietly replace start = 1 in 2
    quietly stset stop, time0(start) id(id) failure(cause == 1)
    _kmqa_expect, rc(459) cmd(kmplot, compete(cause == 2) landmark(1 3) nodraw name(t1, replace)) ///
        text("further follow-up")
    * a censored-looking gap record after the competing event is refused too
    quietly replace start = 2 in 2
    quietly replace cause = 0 in 2
    quietly stset stop, time0(start) id(id) failure(cause == 1)
    _kmqa_expect, rc(459) cmd(kmplot, compete(cause == 2) landmark(1 3) nodraw name(t1, replace)) ///
        text("further follow-up")
}
_kmqa_record, name("T1 competing event followed by a gap and further follow-up -> 459") rc(`=_rc')

**## T2 a second failure of interest (multiple-failure stset): 459
* id 1 fails at t = 1 and again at t = 2; id 2 has the competing event at 3.
* First events: t = 1, n = 2, d1 = 1, F = 1/2; nothing else is a first event
* of interest, so F = 1/2 at t = 1, 2, 3.  The released code counted the
* second failure (0.50, 0.75, 0.75).
capture noisily {
    clear
    input id start stop cause
    1 0 1 1
    1 1 2 1
    2 0 3 2
    end
    quietly stset stop, time0(start) id(id) failure(cause == 1) exit(time .)
    _kmqa_expect, rc(459) cmd(kmplot, compete(cause == 2) landmark(1 2 3) nodraw name(t2, replace)) ///
        text("failure records" "further follow-up" "first event")
    * the same after a gap
    quietly replace start = 1.5 in 2
    quietly stset stop, time0(start) id(id) failure(cause == 1) exit(time .)
    _kmqa_expect, rc(459) cmd(kmplot, compete(cause == 2) landmark(1 2 3) nodraw name(t2, replace)) ///
        text("failure records")
    * a censored record after the failure, under exit(time .)
    quietly replace cause = 0 in 2
    quietly stset stop, time0(start) id(id) failure(cause == 1) exit(time .)
    _kmqa_expect, rc(459) cmd(kmplot, compete(cause == 2) landmark(1 2 3) nodraw name(t2, replace)) ///
        text("failure records")
    * without compete() the multiple-failure KM route is not affected
    kmplot, failure landmark(1 2 3) nodraw name(t2, replace)
    assert "`r(estimator)'" == "km_failure"
}
_kmqa_record, name("T2 failure of interest followed by further follow-up (exit(time .)) -> 459") rc(`=_rc')

**## T3 legal inverses: the event ends follow-up
* (a) Gap before the first event.  id 1: (0,1] censored, (2,3] cause 1;
*     id 2: (0,4] censored.  t = 1: n = 2, no event, F = 0.  t = 3: id 1
*     (2,3] and id 2 at risk, n = 2, d1 = 1, F = 1/2.
* (b) Contiguous splits ending in the event.  id 1: (0,1] 0, (1,3] cause 1;
*     id 2: (0,2] cause 2; id 3: (0,4] 0.  t = 2: n = 3, d2 = 1, S = 2/3,
*     F = 0.  t = 3: n = 2, d1 = 1, F = (2/3)(1/2) = 1/3.  t = 4: F = 1/3.
* (c) T2's data under the default single-failure stset: stset ends id 1 at
*     its first failure, so F = 1/2 at t = 1, 2, 3.
capture noisily {
    tempname L
    clear
    input id start stop cause
    1 0 1 0
    1 2 3 1
    2 0 4 0
    end
    quietly stset stop, time0(start) id(id) failure(cause == 1)
    kmplot, compete(cause == 2) landmark(1 3) nodraw name(t3, replace)
    matrix `L' = r(landmarks)
    assert !missing(`L'[1, 3]) & !missing(`L'[2, 3])
    assert abs(`L'[1, 3] - 0) < 1e-12
    assert abs(`L'[2, 3] - 1/2) < 1e-12

    clear
    input id start stop cause
    1 0 1 0
    1 1 3 1
    2 0 2 2
    3 0 4 0
    end
    quietly stset stop, time0(start) id(id) failure(cause == 1)
    kmplot, compete(cause == 2) landmark(2 3 4) nodraw name(t3, replace)
    matrix `L' = r(landmarks)
    local exp "0 `=1/3' `=1/3'"
    forvalues i = 1/3 {
        local e : word `i' of `exp'
        assert !missing(`L'[`i', 3])
        assert abs(`L'[`i', 3] - `e') < 1e-12
    }
    * exit(time .) with one failure per subject is legal
    quietly stset stop, time0(start) id(id) failure(cause == 1) exit(time .)
    kmplot, compete(cause == 2) landmark(2 3 4) nodraw name(t3, replace)
    matrix `L' = r(landmarks)
    forvalues i = 1/3 {
        local e : word `i' of `exp'
        assert !missing(`L'[`i', 3])
        assert abs(`L'[`i', 3] - `e') < 1e-12
    }

    clear
    input id start stop cause
    1 0 1 1
    1 1 2 1
    2 0 3 2
    end
    quietly stset stop, time0(start) id(id) failure(cause == 1)
    kmplot, compete(cause == 2) landmark(1 2 3) nodraw name(t3, replace)
    matrix `L' = r(landmarks)
    forvalues i = 1/3 {
        assert !missing(`L'[`i', 3])
        assert abs(`L'[`i', 3] - 1/2) < 1e-12
    }
}
_kmqa_record, name("T3 legal inverses: gap before the event, contiguous splits, single-failure stset") rc(`=_rc')

**## T4 a huge weight away from the risk set does not erase it
* (a) Future entrant.  id 1 (0,1] cause 1 w 1; id 2 (0,3] cause 2 w 1;
*     id 3 (2,4] censored, weight W.  t = 1: n = 2, d1 = 1, F = 1/2;
*     t = 3: the competing event adds nothing to F, F = 1/2.  W does not
*     enter either value.  The released code returned 0 and 0 from W = 1e16.
* (b) Past exit.  id 0 (0,.5] censored, weight W, then the same ids 1-2:
*     t = 1: n = 2, F = 1/2 again.
capture noisily {
    tempname L
    clear
    input id start stop cause double w
    1 0 1 1 1
    2 0 3 2 1
    3 2 4 0 1
    end
    foreach W in 1 1e3 1e8 1e12 1e14 1e15 1e16 1e17 1e20 1e30 1e100 {
        quietly replace w = `W' in 3
        quietly stset stop [pw=w], time0(start) id(id) failure(cause == 1)
        kmplot, compete(cause == 2) landmark(1 3) nodraw name(t4, replace)
        matrix `L' = r(landmarks)
        display as text "  future entrant W = `W': F(1) = " %18.15f `L'[1, 3] ///
            ", F(3) = " %18.15f `L'[2, 3]
        assert !missing(`L'[1, 3]) & !missing(`L'[2, 3])
        assert abs(`L'[1, 3] - 1/2) < 1e-12
        assert abs(`L'[2, 3] - 1/2) < 1e-12
    }
    * iweights take the same route
    quietly replace w = 1e16 in 3
    quietly stset stop [iw=w], time0(start) id(id) failure(cause == 1)
    kmplot, compete(cause == 2) landmark(1 3) nodraw name(t4, replace)
    matrix `L' = r(landmarks)
    assert !missing(`L'[1, 3]) & !missing(`L'[2, 3])
    assert abs(`L'[1, 3] - 1/2) < 1e-12
    assert abs(`L'[2, 3] - 1/2) < 1e-12

    clear
    input id start stop cause double w
    0 0 .5 0 1
    1 0 1 1 1
    2 0 3 2 1
    end
    foreach W in 1 1e16 1e100 {
        quietly replace w = `W' in 1
        quietly stset stop [pw=w], time0(start) id(id) failure(cause == 1)
        kmplot, compete(cause == 2) landmark(1 3) nodraw name(t4, replace)
        matrix `L' = r(landmarks)
        assert !missing(`L'[1, 3]) & !missing(`L'[2, 3])
        assert abs(`L'[1, 3] - 1/2) < 1e-12
        assert abs(`L'[2, 3] - 1/2) < 1e-12
    }
}
_kmqa_record, name("T4 huge weight on a future entrant or a past exit leaves F(1) = 1/2") rc(`=_rc')

**## T5 brute-force risk-set oracle
* Independent of kmplot: for every group and every distinct exit time u, the
* weight at risk is the plain sum of w over records with _t0 < u <= _t,
* counted record by record; then the product-limit and the cumulative sum.
* Compared with the saved curve at every saved row (1e-12).
capture program drop _kmrv_brute
program define _kmrv_brute
    version 16.0
    * In memory: st data with variables grp w cmp.  Leaves grp time cif.
    quietly {
        keep if _st == 1
        keep grp _t0 _t _d cmp w
        tempfile rec
        save `"`rec'"'
        gen double d1 = w * (_d == 1)
        gen double d2 = w * (cmp == 1)
        collapse (sum) d1 d2, by(grp _t)
        gen double n = .
        local K = _N
        tempname nn
        forvalues k = 1/`K' {
            local g = grp[`k']
            local u = _t[`k']
            preserve
            use `"`rec'"', clear
            summarize w if grp == `g' & _t0 < `u' & _t >= `u', meanonly
            scalar `nn' = r(sum)
            restore
            replace n = scalar(`nn') in `k'
        }
        sort grp _t
        by grp: gen double s = 1 - (d1 + d2) / n
        by grp: replace s = s * s[_n - 1] if _n > 1
        by grp: gen double cif = sum(cond(_n == 1, 1, s[_n - 1]) * d1 / n)
        rename _t time
        keep grp time cif
    }
end

capture noisily {
    clear
    set seed 20261130
    set obs 70
    gen long id = _n
    gen byte grp = 1 + (_n > 35)
    * entry on a coarse grid so entries tie exits of other records
    gen double t0 = floor(runiform() * 4)
    gen double dur = 1 + floor(runiform() * 8)
    gen double t1 = t0 + dur
    gen byte cause = cond(runiform() < .45, 1, cond(runiform() < .5, 2, 0))
    * unequal weights spanning eight orders of magnitude
    gen double w = 10 ^ (runiform() * 8 - 4)
    * split a third of the subjects: a censored first piece, a gap, the rest
    expand 2 if mod(id, 3) == 0, gen(second)
    sort id second
    by id: gen double start = cond(_N == 2 & _n == 1, t0, cond(_N == 2, t0 + 1.5, t0))
    by id: gen double stop = cond(_N == 2 & _n == 1, t0 + 1, t1 + 1.5 * (_N == 2))
    by id: replace cause = 0 if _N == 2 & _n == 1
    gen byte cmp = (cause == 2)
    quietly stset stop [pw=w], time0(start) id(id) failure(cause == 1)
    assert _st == 1
    kmplot, by(grp) compete(cause == 2) saving("`sv'", replace) nodraw name(t5, replace)
    _kmrv_brute
    rename grp group
    tempfile br
    save `"`br'"'
    use `"`sv'"', clear
    keep if anchor == 0
    keep group time estimate
    duplicates drop
    merge 1:1 group time using `"`br'"', assert(match) nogen
    assert !missing(estimate) & !missing(cif)
    gen double ad = abs(estimate - cif)
    summarize ad, meanonly
    display as text "  brute-force oracle: " r(N) " (group, time) rows, max |diff| = " %10.3e r(max)
    assert !missing(r(N)) & !missing(r(max))
    * 36 distinct (group, exit time) pairs in this seeded fixture; the merge
    * above already requires the same set on both sides
    assert r(N) == 36
    assert r(max) < 1e-12
}
_kmqa_record, name("T5 brute-force risk-set oracle: delayed entry, gaps, splits, groups, pweights") rc(`=_rc')

**## T6 nonpositive or too-small weighted risk set: 459
* iweights may be negative (stset refuses negative pweights, r(402), and drops
* zero weights).  At t = 1 the weight at risk is n, the event weight d = 1 or 2.
* (a) id 1 (0,1] cause 1 w 1, id 2 (0,3] cause 1 w -1: n = 0.
* (b) id 1 (0,1] cause 1 w 2, id 2 (0,3] censored w -1: n = 1 < d = 2.
*     The released code stopped on (a) and (b) with r(498) "internal time
*     alignment failed" (the negative exit weight dropped time 3).
* (c) (a) with id 3 (2,3] censored w 2 entering later: n(1) = 1 - 1 = 0.
* (d) (b) with the same id 3: n(1) = 2 - 1 = 1 < d = 2.
*     On (c) and (d) the released code ran at rc 0 and returned an
*     incidence from a division by n = 0 or with 1 - d/n < 0.
capture noisily {
    clear
    input id start stop cause double w
    1 0 1 1 1
    2 0 3 1 -1
    end
    quietly stset stop [iw=w], time0(start) id(id) failure(cause == 1)
    _kmqa_expect, rc(459) cmd(kmplot, compete(cause == 2) landmark(1 3) nodraw name(t6, replace)) ///
        text("weighted number at risk" "check the stset weights")
    clear
    input id start stop cause double w
    1 0 1 1 2
    2 0 3 0 -1
    end
    quietly stset stop [iw=w], time0(start) id(id) failure(cause == 1)
    _kmqa_expect, rc(459) cmd(kmplot, compete(cause == 2) landmark(1 3) nodraw name(t6, replace)) ///
        text("weighted number at risk")
    clear
    input id start stop cause double w
    1 0 1 1 1
    2 0 3 0 -1
    3 2 3 0 2
    end
    quietly stset stop [iw=w], time0(start) id(id) failure(cause == 1)
    _kmqa_expect, rc(459) cmd(kmplot, compete(cause == 2) landmark(1 3) nodraw name(t6, replace)) ///
        text("weighted number at risk" "at 1 event times")
    quietly replace w = 2 in 1
    quietly stset stop [iw=w], time0(start) id(id) failure(cause == 1)
    _kmqa_expect, rc(459) cmd(kmplot, compete(cause == 2) landmark(1 3) nodraw name(t6, replace)) ///
        text("weighted number at risk" "at 1 event times")
    * legal inverse: a negative iweight that leaves every risk set above its
    * events.  id 1 (0,1] cause 1 w 1; id 2 (0,3] censored w -1; id 3 (0,4]
    * cause 1 w 2.  t = 1: n = 2, d1 = 1, F = 1/2, S = 1/2.  t = 3: no event.
    * t = 4: n = 2, d1 = 2, F = 1/2 + (1/2)(2/2) = 1.
    clear
    input id start stop cause double w
    1 0 1 1 1
    2 0 3 0 -1
    3 0 4 1 2
    end
    quietly stset stop [iw=w], time0(start) id(id) failure(cause == 1)
    kmplot, compete(cause == 2) landmark(1 4) nodraw name(t6, replace)
    tempname L
    matrix `L' = r(landmarks)
    assert !missing(`L'[1, 3]) & !missing(`L'[2, 3])
    assert abs(`L'[1, 3] - 1/2) < 1e-12
    assert abs(`L'[2, 3] - 1) < 1e-12
}
_kmqa_record, name("T6 weighted risk set <= 0 or below the event weight -> 459; legal negative iweight runs") rc(`=_rc')

**## T7 saved standard error at the endpoints
* (a) Two subjects fail from the event of interest at t = 1, 2.  t = 1:
*     F = 1/2, var = S0^2 d1 (n - d1) / n^3 = 1/8, se = sqrt(1/8); ln(-ln)
*     bounds F^exp(-/+ z se / (F ln F)).  t = 2: F = 1, every subject has
*     failed: se, lower and upper all missing (the delta-method variance is
*     degenerate there; the help promises missing).  The released code saved
*     se = 0 at F = 1.
* (b) id 1 fails at t = 1, id 2 has the competing event at t = 2: all-cause
*     survival 0 but F = 1/2; at t = 2 the a = 2 term has n = d (dropped) and
*     d1 = 0, so var stays 1/8 and the se and bounds are kept.
* (c) Ten subjects all failing from the event of interest at t = 1 .. 10
*     (and fweights): the last F is 1 up to rounding; its se is missing.
capture noisily {
    clear
    input id stop d
    1 1 1
    2 2 1
    end
    quietly stset stop, failure(d) id(id)
    kmplot, compete(d == 2) ci saving("`sv'", replace) nodraw name(t7, replace)
    use "`sv'", clear
    scalar z = invnormal(.975)
    scalar se1 = sqrt(1/8)
    scalar lo1 = .5 ^ exp(-z * se1 / (.5 * ln(.5)))
    scalar hi1 = .5 ^ exp(z * se1 / (.5 * ln(.5)))
    quietly count if anchor == 0 & time == 1
    assert r(N) == 1
    quietly count if anchor == 0 & time == 2
    assert r(N) == 1
    * t = 1
    quietly summarize estimate if anchor == 0 & time == 1, meanonly
    assert abs(r(mean) - .5) < 1e-12
    quietly summarize se if anchor == 0 & time == 1, meanonly
    assert r(N) == 1
    assert abs(r(mean) - se1) < 1e-12
    quietly summarize lower if anchor == 0 & time == 1, meanonly
    assert r(N) == 1
    assert abs(r(mean) - lo1) < 1e-12
    quietly summarize upper if anchor == 0 & time == 1, meanonly
    assert r(N) == 1
    assert abs(r(mean) - hi1) < 1e-12
    * t = 2: F = 1; se, lower and upper each missing
    quietly summarize estimate if anchor == 0 & time == 2, meanonly
    assert r(N) == 1
    assert abs(r(mean) - 1) < 1e-12
    assert missing(se) if anchor == 0 & time == 2
    assert missing(lower) if anchor == 0 & time == 2
    assert missing(upper) if anchor == 0 & time == 2
    * the anchor (F = 0): se missing too
    assert missing(se) if anchor == 1

    clear
    input id stop d
    1 1 1
    2 2 2
    end
    quietly stset stop, failure(d == 1) id(id)
    kmplot, compete(d == 2) ci saving("`sv'", replace) nodraw name(t7, replace)
    use "`sv'", clear
    quietly summarize estimate if anchor == 0 & time == 2, meanonly
    assert r(N) == 1
    assert abs(r(mean) - .5) < 1e-12
    quietly summarize se if anchor == 0 & time == 2, meanonly
    assert r(N) == 1
    assert abs(r(mean) - sqrt(1/8)) < 1e-12
    quietly count if anchor == 0 & time == 2 & !missing(lower) & !missing(upper)
    assert r(N) == 1

    foreach wt in none fw {
        clear
        quietly set obs 10
        gen long id = _n
        gen double stop = _n
        gen byte d = 1
        gen int fw = 3
        if "`wt'" == "none" quietly stset stop, failure(d == 1) id(id)
        else quietly stset stop [fw=fw], failure(d == 1) id(id)
        kmplot, compete(d == 2) ci saving("`sv'", replace) nodraw name(t7, replace)
        use "`sv'", clear
        quietly summarize estimate if anchor == 0 & time == 10, meanonly
        assert r(N) == 1
        assert abs(r(mean) - 1) < 1e-12
        display as text "  `wt': F(10) - 1 = " %10.3e r(mean) - 1
        assert missing(se) if anchor == 0 & time == 10
        assert missing(lower) if anchor == 0 & time == 10
        assert missing(upper) if anchor == 0 & time == 10
        * every earlier time has 0 < F < 1 and keeps its se
        quietly count if anchor == 0 & time < 10 & !missing(se) & se > 0
        assert r(N) == 9
    }
}
_kmqa_record, name("T7 se missing at cumulative incidence 1, apart from the bounds; kept where only all-cause S is 0") rc(`=_rc')

_kmqa_finish, suite("test_kmplot_cif_review")
