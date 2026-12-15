* test_kmplot_cif_edges.do
* Competing risks with tied exits, signed weights and near-endpoint inference
* Author: Timothy P Copeland, Karolinska Institutet
* Created: 2026-12-15

clear all
version 16.0
set varabbrev off
quietly do "_kmplot_qa_common.do"
quietly do "_kmplot_qa_cifsupport.do"
_kmplot_qa_bootstrap
_kmqa_init

**## One distinct exit time within an arm
* At t=1 in arm 0, all three fail, two from cause 1. Coviello and
* Boggess (2004, p. 104) give F=2/3 and variance 2(3-2)/3^3 = 2/27.
* In arm 1, the sole subject fails at t=2. Both groups have reached
* their absorbing state at the second landmark.
capture noisily {
    clear
    input byte arm t cause
    0 1 1
    0 1 1
    0 1 2
    1 2 1
    end
    quietly stset t, failure(cause == 1)
    tempfile curve
    kmplot, by(arm) compete(cause == 2) landmark(1 2) ci ///
        saving("`curve'", replace) nodraw name(cif_tie, replace)
    tempname L
    matrix `L' = r(landmarks)
    assert rowsof(`L') == 4
    forvalues i = 1/2 {
        assert abs(`L'[`i', 3] - 2/3) < 1e-12
        assert 0 < `L'[`i', 4] & `L'[`i', 4] < 2/3
        assert 2/3 < `L'[`i', 5] & `L'[`i', 5] < 1
    }
    assert `L'[3, 3] == 0 & `L'[4, 3] == 1
    use "`curve'", clear
    keep if group == 1 & !anchor
    assert _N == 3
    assert time == 1 & abs(estimate - 2/3) < 1e-12
    assert abs(se - sqrt(2/27)) < 1e-12
}
_kmqa_record, name("CIF with a single tied exit time in one arm") rc(`=_rc')

**## Signed event weights
* n=2 and total event weight 1 at t=1, but d1=-1 produces F(1)=-1/2.
capture noisily {
    clear
    input byte t cause double w
    1 1 -1
    1 2  2
    2 1  1
    end
    quietly stset t [iw=w], failure(cause == 1)
    _kmqa_expect, rc(459) cmd(kmplot, compete(cause == 2) landmark(1 2) nodraw) ///
        text("compete()" "weight")
}
_kmqa_record, name("Refuse negative failure weight despite a positive total") rc(`=_rc')

* n=1.25, d1=2, d2=-1 at t=1. Checking d1+d2 alone admits F(1)=1.6.
capture noisily {
    clear
    input byte t cause double w
    1 1  2
    1 2 -1
    2 1 .25
    end
    quietly stset t [iw=w], failure(cause == 1)
    _kmqa_expect, rc(459) cmd(kmplot, compete(cause == 2) landmark(1 2) nodraw) ///
        text("compete()" "weight")
}
_kmqa_record, name("Refuse negative competing weight despite a positive total") rc(`=_rc')

**## A last event tie with decimal weights
* By t=1 the earlier censor is gone and the entire risk set has failed.
* The incidence at t=2 must still be .1/(.1+.2+.3) = 1/6. The distinct
* entry times make the order of addition in the risk set reproducible.
capture noisily {
    clear
    input double (start t cause w)
    0  .5 0  1
    0   1 1 .1
    .1  1 2 .2
    .2  1 2 .3
    end
    quietly stset t [pw=w], failure(cause == 1) time0(start)
    kmplot, compete(cause == 2) landmark(1 2) nodraw name(cif_last, replace)
    tempname L
    matrix `L' = r(landmarks)
    assert abs(`L'[1, 3] - 1/6) < 1e-12
    assert abs(`L'[2, 3] - 1/6) < 1e-12
}
_kmqa_record, name("All-cause survival reaches zero at a decimal-weight tie") rc(`=_rc')

**## Variance near cumulative incidence one
* With complete follow-up and N=100 million, F=k/N and the binomial
* variance is k(N-k)/N^3. At t=3 only one subject remains at risk.
* Check the uncertainty just before and after the last event for both
* causes. A competing event at t=4 leaves F and its variance unchanged.
foreach last in 1 2 {
    capture noisily {
        clear
        quietly set obs 4
        gen byte t = _n
        gen byte cause = cond(t == 4, `last', 1)
        gen long w = cond(t == 1, 99999997, 1)
        quietly stset t [fw=w], failure(cause == 1)
        tempfile curve
        kmplot, compete(cause == 2) ci nodraw saving("`curve'", replace) ///
            name(cif_prec, replace)
        use "`curve'", clear
        drop if anchor
        assert _N == 4
        gen double left = max(4 - time, `last' == 2)
        gen double truth = sqrt(left * (1e8 - left) / 1e24)
        assert abs(estimate - (1 - left / 1e8)) < 1e-14
        assert abs(se / truth - 1) < 1e-10 if left > 0
        assert 0 < lower & lower < estimate & estimate < upper & upper < 1 if left > 0
        assert missing(se) & missing(lower) & missing(upper) if left == 0
    }
    _kmqa_record, name("Near-terminal fweight variance, last cause `last'") rc(`=_rc')
}

**## Nonfinite risk totals
* Ten weights of 1e307 overflow the risk sum. A missing denominator
* silently zeroed every jump, including F(1)=1/10.
capture noisily {
    clear
    quietly set obs 10
    gen byte t = _n
    gen byte cause = 1 + (t == 2)
    gen double w = 1e307
    quietly stset t [pw=w], failure(cause == 1)
    _kmqa_expect, rc(459) cmd(kmplot, compete(cause == 2) landmark(1 10) nodraw) ///
        text("compete()" "weight")
}
_kmqa_record, name("Refuse overflow in the weighted risk set") rc(`=_rc')

**## A signed risk set can vanish even when event records are present
* The two weights at t=1 sum to zero. A zero event-weight total does
* not define a zero hazard when its denominator is also zero.
capture noisily {
    clear
    input byte t cause w
    1 1  1
    1 1 -1
    end
    quietly stset t [iw=w], failure(cause == 1)
    _kmqa_expect, rc(459) cmd(kmplot, compete(cause == 2) landmark(1) nodraw) ///
        text("compete()" "weighted number at risk")
}
_kmqa_record, name("Refuse a zero risk set when event weights cancel") rc(`=_rc')

**## Administrative exit precedes a competing event
* The first record sets id 1's exit at 2 ([ST] stset, exit()). Its
* competing event at 3 is unobserved, even if the first record is
* filtered out. At 3 one of the two remaining subjects fails, F=1/2.
capture noisily {
    clear
    input byte id start t cause cut
    1 0 1 0 2
    1 1 3 2 9
    2 0 3 1 9
    3 0 4 0 9
    end
    quietly stset t, id(id) time0(start) failure(cause == 1) exit(time cut)
    assert _t == 2 & !_d if cause == 2
    foreach subset in "" "if t > 1" {
        kmplot `subset', compete(cause == 2) landmark(2 3) nodraw name(cif_cut, replace)
        tempname L
        matrix `L' = r(landmarks)
        assert `L'[1, 3] == 0 & `L'[2, 3] == .5
    }
    * When the event coincides with the actual cutoff it counts.
    quietly replace cut = 3 if id == 1 & t == 1
    quietly stset t, id(id) time0(start) failure(cause == 1) exit(time cut)
    kmplot, compete(cause == 2) landmark(3) nodraw name(cif_cut, replace)
    matrix `L' = r(landmarks)
    assert abs(`L'[1, 3] - 1/3) < 1e-12

    * Shift each subject's origin separately and scale raw time by 2.
    * The cut and uncut cases must still differ on the analysis clock.
    gen int origin = 100 * id
    foreach v in t start cut {
        quietly replace `v' = `v' + origin
    }
    foreach stop in 2 3 {
        quietly replace cut = origin + `stop' if id == 1 & t == origin + 1
        quietly stset t, id(id) time0(start) failure(cause == 1) ///
            origin(time origin) scale(2) exit(time cut)
        kmplot, compete(cause == 2) landmark(1.5) nodraw name(cif_cut, replace)
        matrix `L' = r(landmarks)
        assert abs(`L'[1, 3] - 1/`stop') < 1e-12
    }
}
_kmqa_record, name("Use the subject's stset exit across split records") rc(`=_rc')

**## An altered stset weight must not silently erase the first event
* Originally each subject has weight 1 and F(1)=1/3. Dropping the
* missing event weight inside the summation gives F(1)=0 with N=3.
capture noisily {
    clear
    input byte t cause w
    1 1 1
    2 2 1
    3 1 1
    end
    quietly stset t [pw=w], failure(cause == 1)
    quietly replace w = .a if t == 1
    _kmqa_expect, rc(459) cmd(kmplot, compete(cause == 2) landmark(1) nodraw) ///
        text("weight")
    kmplot if t > 1, compete(cause == 2) landmark(3) nodraw name(cif_wt, replace)
    tempname L
    matrix `L' = r(landmarks)
    assert r(N) == 2 & `L'[1, 3] == .5
}
_kmqa_record, name("Reject a missing weight inside the stset sample only") rc(`=_rc')

_kmqa_finish, suite("test_kmplot_cif_edges")
