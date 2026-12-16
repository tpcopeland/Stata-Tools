* test_kmplot_v104.do
* Precision, weight validity and option handling in kmplot 1.0.4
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

**# Adjacent doubles correspond to different failure times
capture program drop _km104_data
program define _km104_data
    version 16.0
    clear
    quietly set obs 4
    quietly generate double t = 1 + (_n-1)*c(epsdouble)
    quietly generate byte d = 1
    quietly generate byte g = mod(_n,2)
    quietly stset t, failure(d)
end

capture noisily {
    _km104_data
    * Two of four fail at or before the second distinct double.
    kmplot, median landmark(1 1.0000000000000002) nodraw
    tempname L M
    matrix `L' = r(landmarks)
    matrix `M' = r(medians)
    assert `L'[1,3] == .75 & `L'[2,3] == .5
    assert `L'[2,2] == 1 + c(epsdouble)
    assert r(median_1) == `L'[2,2] & `M'[1,2] == `L'[2,2]
}
_kmqa_record, name("Median preserves the exact crossing time") rc(`=_rc')

capture noisily {
    _km104_data
    kmplot, failure tmax(1.0000000000000002) nodraw
    assert r(tmax) == 1 + c(epsdouble)
    assert !missing(r(ymax))
    assert r(ymax) >= .5 & r(ymax) < .75
    capture kmplot, failure tmax(1.0000000000000002) ymax(.4) nodraw
    assert _rc == 198
}
_kmqa_record, name("Horizon includes the second jump and no later jumps") rc(`=_rc')

capture noisily {
    _km104_data
    quietly replace t = _n
    quietly stset t, failure(d)
    foreach sep in " " "," ", " {
        kmplot, by(g) pvalue pvalueat(.12345678901234567`sep'1.0000000000000002) nodraw
        assert r(pvalue_y) == .12345678901234567 & r(pvalue_x) == 1 + c(epsdouble)
    }
}
_kmqa_record, name("Explicit annotation coordinates retain precision and order") rc(`=_rc')

**# Probability and median boundaries
capture noisily {
    _km104_data
    quietly replace t = _n
    quietly replace d = (_n < 3)
    * At t=1, 50,000,001 of 100,000,000 survive. At t=2 only one survives.
    quietly generate long w = cond(_n == 1,49999999,cond(_n == 2,50000000,1))
    quietly stset t if _n <= 3 [fw=w], failure(d)
    foreach mode in "" "failure" {
        kmplot, median `mode' landmark(1 2) nodraw
        tempname L
        matrix `L' = r(landmarks)
        assert abs(`L'[1,3] - cond("`mode'" == "", .50000001, .49999999)) < 1e-14
        assert r(median_1) == 2
    }
}
_kmqa_record, name("An actual survivor above half delays the median") rc(`=_rc')

* 1.0.5: .4 of .8 fail at t=1, so S(1) is one half by design. Stored as
* float, the weights give S(1) = .5000000047.
foreach ty in float double {
    foreach wt in pw iw {
        foreach mode in "" "failure" {
            capture noisily {
                clear
                quietly set obs 3
                quietly generate byte t = cond(_n == 1, 1, cond(_n == 2, 5, 9))
                quietly generate byte d = 1
                quietly generate `ty' w = cond(_n == 1, .4, cond(_n == 2, .1, .3))
                quietly stset t [`wt'=w], failure(d)
                kmplot, median `mode' nodraw
                tempname M
                matrix `M' = r(medians)
                assert r(median_1) == 1 & `M'[1,2] == 1
            }
            _kmqa_record, name("`ty' `wt' decimal weights tie at one half `mode'") rc(`=_rc')
        }
    }
}

* Thirty groups with decimal weights: the median must be the one that the same
* weights times 10 give as fweights, where S is exact. Every even group fails
* exactly half its weight at t=1.
foreach wt in pw iw {
    foreach mode in "" "failure" {
        capture noisily {
            clear
            set seed 77
            quietly set obs 30
            quietly generate byte g = _n
            quietly expand 3 + mod(_n, 9)
            quietly bysort g: generate byte t = _n
            quietly generate long iw = 1 + floor(20 * runiform())
            quietly generate byte d = runiform() < .8
            quietly bysort g (t): egen long rest = total(cond(_n > 1, iw, 0))
            quietly replace iw = rest if t == 1 & mod(g, 2) == 0
            quietly replace d = 1 if t == 1 & mod(g, 2) == 0
            quietly generate float w = iw / 10
            quietly stset t [fw=iw], failure(d)
            kmplot, by(g) median `mode' nodraw
            tempname A B
            matrix `A' = r(medians)
            quietly stset t [`wt'=w], failure(d)
            kmplot, by(g) median `mode' nodraw
            matrix `B' = r(medians)
            forvalues j = 1/30 {
                if mod(`j', 2) == 0 assert `A'[`j',2] == 1
                assert `A'[`j',2] == `B'[`j',2]
            }
        }
        _kmqa_record, name("float `wt' medians equal the whole-number medians `mode'") rc(`=_rc')
    }
}

* Only float rounding counts as a tie. Whole-number float weights are exact,
* and S(1) = 8388609/16777216 is above one half; so is .500001.
capture noisily {
    clear
    quietly set obs 3
    quietly generate byte t = _n
    quietly generate byte d = _n < 3
    quietly generate float w = cond(_n == 1, 8388607, cond(_n == 2, 8388608, 1))
    quietly stset t [iw=w], failure(d)
    foreach mode in "" "failure" {
        kmplot, median `mode' nodraw
        assert r(median_1) == 2
    }
    quietly replace w = cond(_n == 1, .499999, cond(_n == 2, .5, .000001))
    quietly stset t [pw=w], failure(d)
    foreach mode in "" "failure" {
        kmplot, median `mode' nodraw
        assert r(median_1) == 2
    }
}
_kmqa_record, name("Float weights do not move a curve that is really above half") rc(`=_rc')

* Two weights of 1e7 and a small one that never fails: S(1) is above one half
* by 2e-9 to 1.3e-8, less than float rounding can do, but the weights are known
* exactly, so the median is not reached. .5 and .03125 are exact in float; .4
* and .123456 are read back as the decimals typed. by() adds a group that does
* tie, with its own decimals, so each group is judged on its own weights.
foreach small in .5 .03125 .4 .123456 {
    foreach wt in pw iw {
        foreach mode in "" "failure" {
            capture noisily {
                clear
                quietly set obs 6
                quietly generate byte g = 1 + (_n > 3)
                quietly bysort g: generate byte t = _n
                quietly generate byte d = t == 1
                quietly generate float w = cond(t < 3, 1e7, `small') if g == 1
                quietly replace w = cond(t == 1, .4, cond(t == 2, .1, .3)) if g == 2
                quietly stset t [`wt'=w], failure(d)
                kmplot, by(g) median `mode' nodraw
                assert missing(r(median_1))
                assert r(median_2) == 1
            }
            _kmqa_record, name("float `wt' 1e7 and `small' stay above half `mode'") rc(`=_rc')
        }
    }
}

* 4/3 and 8/3 have no short decimal. Against a failing weight of 4 they tie.
foreach mode in "" "failure" {
    capture noisily {
        clear
        quietly set obs 3
        quietly generate byte t = _n
        quietly generate byte d = _n == 1
        quietly generate float w = cond(_n == 1, 4, cond(_n == 2, 4/3, 8/3))
        quietly stset t [pw=w], failure(d)
        kmplot, median `mode' nodraw
        assert r(median_1) == 1
    }
    _kmqa_record, name("Float thirds tie at one half `mode'") rc(`=_rc')
}

capture noisily {
    _km104_data
    quietly replace t = _n
    quietly generate double w = cond(_n == 1,-1,1)
    quietly stset t [iw=w], failure(d)
    * The first weighted jump is -1/2 and would take survival to 1.5.
    _kmqa_expect, rc(459) cmd(kmplot, ci landmark(1) nodraw) text("weight")
    kmplot if w > 0, landmark(2) nodraw
    tempname L
    matrix `L' = r(landmarks)
    assert r(N) == 3 & abs(`L'[1,3] - 2/3) < 1e-12
}
_kmqa_record, name("Invalid weighted event mass is checked on the analysis sample") rc(`=_rc')

**# Input validation precedes any writes
foreach opt in saving risksaving export {
    capture noisily {
        _km104_data
        tempfile keep
        local other = cond("`opt'" == "saving", "risksaving", "saving")
        capture kmplot, `opt'(, replace) `other'("`keep'", replace)
        local rc = _rc
        capture confirm file "`keep'"
        assert _rc == 601 & `rc' == 198
    }
    _kmqa_record, name("Blank `opt' filename cannot trigger a sibling write") rc(`=_rc')
}

foreach opt in median pvalue {
    capture noisily {
        _km104_data
        quietly replace t = _n
        quietly stset t, failure(d)
        _kmqa_expect, rc(198) cmd(kmplot, by(g) `opt' `opt'format(%21x) nodraw) text("`opt'format()")
        kmplot, by(g) `opt' `opt'format(%9.3e) nodraw
        assert r(N) == 4 & r(n_groups) == 2
    }
    _kmqa_record, name("Use decimal display formats for `opt'") rc(`=_rc')
}

**# Group identity
capture noisily {
    _km104_data
    quietly replace t = _n
    quietly generate double arm = 1 + (1 + (_n > 2))*c(epsdouble)
    quietly stset t, failure(d)
    tempfile curve
    kmplot, by(arm) byorder(1.0000000000000004) landmark(1) nodraw saving("`curve'")
    tempname L
    matrix `L' = r(landmarks)
    assert `L'[1,3] == 1 & `L'[2,3] == .5
    assert "`r(group_labels)'" == "arm=1.0000000000000004 | arm=1.0000000000000002"
    use "`curve'", clear
    assert group_label == cond(group == 1,"arm=1.0000000000000004","arm=1.0000000000000002")
}
_kmqa_record, name("Adjacent doubles have distinct labels in plot order") rc(`=_rc')

capture noisily {
    _km104_data
    quietly replace g = g + 1
    _kmqa_expect, rc(198) cmd(kmplot, by(g) byorder(1.0000000000000002(1)2.0000000000000004) nodraw) text("whole number")
    kmplot, by(g) byorder(2(-1)1) nodraw
    assert "`r(group_labels)'" == "g=2 | g=1"
}
_kmqa_record, name("Check range operands before numlist rounds them") rc(`=_rc')

**# Display settings must not change arithmetic
capture noisily {
    _km104_data
    quietly replace t = _n/10
    quietly stset t, failure(d)
    set dp comma
    kmplot, median tmax(.25) landmark(.1 .2 .3) nodraw
    tempname L
    matrix `L' = r(landmarks)
    assert c(dp) == "comma" & r(tmax) == .25 & r(median_1) == .2
    assert `L'[1,3] == .75 & `L'[2,3] == .5 & `L'[3,3] == .25
    capture kmplot, tmax(-.25) nodraw
    assert _rc == 198 & c(dp) == "comma"
}
local rc = _rc
set dp period
_kmqa_record, name("Decimal comma survives successful and refused calls") rc(`rc')

**# Weighted sums
capture noisily {
    clear
    quietly set obs 10
    quietly generate byte t = _n
    quietly generate byte d = 1
    quietly generate double w = 1e307
    quietly stset t [pw=w], failure(d)
    * A nonfinite starting risk sum previously produced S(1)=1, not .9.
    _kmqa_expect, rc(459) cmd(kmplot, landmark(1) nodraw) text("weight")
}
_kmqa_record, name("Nonfinite KM risk weights do not produce a flat curve") rc(`=_rc')

**# A single weighted jump can be strictly below one half
capture noisily {
    clear
    quietly set obs 2
    quietly generate double t = _n
    quietly generate byte d = _n == 1
    quietly generate double w = 1 + 8*c(epsdouble)*(_n == 2)
    quietly stset t [pw=w], failure(d)
    foreach mode in "" "failure" {
        kmplot, median `mode' landmark(1) nodraw
        tempname L M
        matrix `L' = r(landmarks)
        matrix `M' = r(medians)
        assert !missing(`L'[1,3])
        assert `L'[1,3] == cond("`mode'" == "", w[2], w[1]) / (w[1]+w[2])
        assert missing(r(median_1)) & missing(`M'[1,2])
    }
}
_kmqa_record, name("A single jump below one half never reaches the median") rc(`=_rc')

**# Rare events need distinct axis labels
capture noisily {
    clear
    input byte t byte d long w
    1 1 1
    2 0 99999999
    end
    quietly stset t [fw=w], failure(d)
    tempfile svg
    kmplot, failure export("`svg'", as(svg) replace)
    tempname top
    scalar `top' = r(ymax)
    assert inrange(scalar(`top'), 1e-8, 2e-8)
    _kmqa_svgtext using "`svg'"
    keep if vis & endanc & !rot
    generate double tick = real(txt)
    assert !missing(tick)
    isid tick
    quietly summarize tick, meanonly
    assert inrange(r(N), 3, 8) & r(min) == 0 & abs(r(max) - scalar(`top')) < 1e-19
}
_kmqa_record, name("Rare-event y labels are distinct and span the curve") rc(`=_rc')

**# Explicit range members and steps retain their last significant digit
capture noisily {
    clear
    input double t byte d
    1 0
    1.1000000000000003 1
    1.3 0
    2 0
    end
    quietly stset t, failure(d)
    foreach spec in "1 1.1000000000000003 to 1.4" "0(1.1000000000000003)1.3" {
        kmplot, landmark(`spec') nodraw
        tempname L
        matrix `L' = r(landmarks)
        assert `L'[2,2] == 1.1000000000000003 & abs(`L'[2,3]-2/3) < 1e-14
    }
}
_kmqa_record, name("High precision range members stay on the event") rc(`=_rc')

**# Finite totals can have squares beyond double precision
capture noisily {
    clear
    quietly set obs 3
    quietly generate byte t = _n
    quietly generate double w = 1e160
    quietly stset t [fw=w], failure(t==1)
    tempfile curve
    kmplot, compete(t==2) ci landmark(1 2) nodraw saving("`curve'", replace)
    use "`curve'", clear
    quietly count if !anchor & time >= 1
    assert r(N) == 3
    assert abs(estimate-1/3) < 1e-15 & !missing(lower, upper) if !anchor
    assert abs(se / sqrt((2/27)/1e160) - 1) < 1e-14 if !anchor
}
_kmqa_record, name("CIF SE stays finite when n squared overflows") rc(`=_rc')

**# Quoted text must survive both masked count positions
capture noisily {
    clear
    quietly set obs 3
    quietly generate byte t = _n
    quietly stset t, failure(t==1)
    tempfile svg
    kmplot, risktable riskevents timepoints(1) ///
        riskmask(4, text(`"Small "count" cell"')) export("`svg'", as(svg) replace)
    _kmqa_svgtext using "`svg'"
    quietly count if vis & txt == `"Small "count" cell (Small "count" cell)"'
    assert r(N) == 1
}
_kmqa_record, name("Masked risk and event labels keep literal quotes") rc(`=_rc')

capture noisily {
    _km104_data
    quietly replace t = _n
    quietly stset t, failure(d)
    kmplot, landmark(1,2,3/4) timepoints(1,2,3/4) risktable nodraw
    tempname L R
    matrix `L' = r(landmarks)
    matrix `R' = r(risktable)
    assert rowsof(`L') == 4 & rowsof(`R') == 4
    forvalues j = 1/4 {
        assert `L'[`j',2] == `j' & `L'[`j',3] == (4-`j')/4
        assert `R'[`j',2] == `j' & `R'[`j',3] == 5-`j'
    }
}
_kmqa_record, name("Comma-separated numlists include all risk and landmark times") rc(`=_rc')

_kmqa_finish, suite("test_kmplot_v104")
