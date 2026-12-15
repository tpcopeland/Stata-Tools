* test_kmplot_mixed.do
* Float follow-up and exact administrative times at the same requested landmark
* Author: Timothy P Copeland, Karolinska Institutet

clear all
version 16.0
set varabbrev off
quietly do "_kmplot_qa_common.do"
quietly do "_kmplot_qa_cifsupport.do"
_kmplot_qa_bootstrap
_kmqa_init

**## One arm's observation times must not move another arm's boundaries
foreach tp in .3 .7 {
    capture noisily {
        clear
        quietly set obs 6
        generate byte arm = ceil(_n / 2)
        generate float t = cond(_n == 1, `tp', 1)
        generate byte failed = _n == 1
        generate double cut = cond(arm == 2, `tp', 1)
        generate double entry = cond(arm == 3, `tp', 0)
        quietly stset t, failure(failed) enter(time entry) exit(time cut)
        assert _t == float(`tp') & _d == 1 in 1
        assert _t == `tp' if arm == 2
        assert _t0 == `tp' if arm == 3
        tempfile risk
        kmplot, by(arm) landmark(`tp') timepoints(`tp') tmax(`tp') ///
            risksaving("`risk'", replace) noriskmask nodraw
        tempname R L
        matrix `R' = r(risktable)
        matrix `L' = r(landmarks)
        assert rowsof(`R') == 3 & rowsof(`L') == 3
        assert `R'[1, 3] == 2 & `R'[1, 4] == 1 & `R'[1, 5] == 0
        assert `R'[2, 3] == 2 & `R'[2, 4] == 0 & `R'[2, 5] == 2
        assert `R'[3, 3] == 0 & `R'[3, 4] == 0 & `R'[3, 5] == 0
        assert `L'[1, 3] == .5 & `L'[2, 3] == 1 & `L'[3, 3] == 1
        kmplot if arm == 2, landmark(`tp') timepoints(`tp') risktable noriskmask nodraw
        assert r(risktable)[1, 3] == `R'[2, 3]
        assert r(landmarks)[1, 3] == `L'[2, 3]
        use "`risk'", clear
        assert _N == 3 & time == `tp'
        assert at_risk == cond(group == 3, 0, 2)
        assert censored == 2 * (group == 2)
    }
    _kmqa_record, name("Independent group cutoffs at `tp'") rc(`=_rc')
}

**## Exact cutoffs between the requested time and its float value keep their order
foreach tp in .3 .7 {
    capture noisily {
        clear
        quietly set obs 5
        generate float t = cond(_n == 1, `tp', 1)
        generate byte failed = _n == 1
        generate double middle = (`tp' + float(`tp')) / 2
        generate double cut = cond(_n == 2, `tp', cond(_n == 3, middle, 1))
        generate double entry = cond(_n == 4, `tp', cond(_n == 5, middle, 0))
        quietly stset t, failure(failed) enter(time entry) exit(time cut)
        * At the requested time the failure and the exact censor are at risk.
        * Exactly one of the two records ending or starting at middle is at risk.
        kmplot, landmark(`tp') risktable timepoints(`tp') noriskmask nodraw
        tempname R L
        matrix `R' = r(risktable)
        matrix `L' = r(landmarks)
        assert `R'[1, 2] == `tp' & `L'[1, 2] == `tp'
        assert `R'[1, 3] == 3 & `R'[1, 4] == 1
        assert `R'[1, 5] == 1 + (middle < `tp')
        * At the recorded failure time, three subjects are at risk in either ordering.
        assert abs(`L'[1, 3] - 2/3) < 1e-12
    }
    _kmqa_record, name("Both precisions in one arm at `tp'") rc(`=_rc')
}

**## The final float event supports the landmark even with an intermediate censor
capture noisily {
    clear
    quietly set obs 2
    generate float t = cond(_n == 1, .7, 1)
    generate byte failed = _n == 1
    generate double cut = cond(failed, 1, (.7 + float(.7)) / 2)
    quietly stset t, failure(failed) exit(time cut)
    assert _t[1] < _t[2] & _t[2] < .7
    kmplot, landmark(.7) timepoints(.7) risktable noriskmask nodraw
    assert r(risktable)[1, 3] == 1 & r(risktable)[1, 5] == 1
    assert r(landmarks)[1, 3] == .5
}
_kmqa_record, name("Float exit supports a landmark past the largest raw time") rc(`=_rc')

**## Both administrative censor marks must be drawn at tmax(.7)
capture noisily {
    clear
    quietly set obs 4
    generate byte arm = ceil(_n / 2)
    generate float t = cond(_n == 1, .7, 1)
    generate byte failed = _n == 1
    generate double cut = cond(arm == 2, .7, 1)
    quietly stset t, failure(failed) exit(time cut)
    tempfile graph
    kmplot, by(arm) censor tmax(.7) colors(blue red) legend(off) ///
        export("`graph'.svg", replace)
    * Pipe markers are SVG lines with round caps, while curves are paths.
    _kmplot_assert_file_line_count using "`graph'.svg", ///
        pattern(`"stroke-linecap="round" style="fill:none;stroke:#FF0000;"') expected(2)
}
_kmqa_record, name("Draw exact administrative censor marks at the plot limit") rc(`=_rc')

_kmqa_finish, suite("test_kmplot_mixed")
