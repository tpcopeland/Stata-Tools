* test_kmplot_risk_edges.do
* Requested-time boundaries and precision of weighted risk counts
* Author: Timothy P Copeland, Karolinska Institutet

clear all
version 16.0
set varabbrev off
local qa_dir "`c(pwd)'"
quietly do "`qa_dir'/_kmplot_qa_common.do"
quietly do "`qa_dir'/_kmplot_qa_cifsupport.do"
_kmplot_qa_bootstrap
_kmqa_init

**# Administrative exit
* Two failures at .1 and .2 leave two people at risk just before the
* administrative end. Stata stores this cutoff as a double, even when
* follow-up is float. Rounding .3 up loses both people. Rounding .7 down
* loses both cumulative censoring exits.
foreach cutoff in .3 .7 {
    capture noisily {
        clear
        quietly set obs 4
        generate float followup = real(word(".1 .2 1 2", _n))
        generate byte failed = 1
        quietly stset followup, failure(failed) exit(time `cutoff')
        assert _t == `cutoff' & _d == 0 if followup >= 1
        tempfile risk
        kmplot, risksaving("`risk'", replace) timepoints(.1 .2 `cutoff') ///
            landmark(.1 .2 `cutoff') noriskmask nodraw
        tempname R L
        matrix `R' = r(risktable)
        matrix `L' = r(landmarks)
        assert rowsof(`R') == 3 & rowsof(`L') == 3
        assert `R'[1, 4] == 1 & `R'[2, 4] == 2
        assert `R'[3, 2] == `cutoff' & `R'[3, 3] == 2
        assert `R'[3, 4] == 2 & `R'[3, 5] == 2
        assert abs(`L'[1, 3] - .75) < 1e-12
        assert abs(`L'[2, 3] - .5) < 1e-12
        assert abs(`L'[3, 3] - .5) < 1e-12
        use "`risk'", clear
        assert _N == 3 & time[3] == `cutoff'
        assert at_risk[3] == 2 & events[3] == 2 & censored[3] == 2
    }
    _kmqa_record, name("Float follow-up and exact exit at `cutoff'") rc(`=_rc')
}

**# Delayed entry
* The open left endpoint excludes all four people at .3. They are all
* at risk at the first event, .5. The cutoff is independent of follow-up.
capture noisily {
    clear
    quietly set obs 4
    generate float followup = _n / 2
    generate byte failed = mod(_n, 2)
    quietly stset followup, failure(failed) enter(time .3)
    assert _t0 == .3
    kmplot, risktable timepoints(0 .3 .4 .5) noriskmask nodraw
    tempname R
    matrix `R' = r(risktable)
    assert rowsof(`R') == 4
    assert `R'[1, 3] == 0 & `R'[2, 3] == 0
    assert `R'[3, 3] == 4 & `R'[4, 3] == 4 & `R'[4, 4] == 1
}
_kmqa_record, name("Float follow-up and exact delayed entry") rc(`=_rc')

**# Masking and weighted companions
* The last two records are censored at .3. Their combined weight is 9,
* but two contributing people must be masked under a threshold of 3.
capture noisily {
    clear
    quietly set obs 4
    generate float followup = real(word(".1 .2 1 2", _n))
    generate byte failed = 1
    generate byte id = _n
    generate byte wt = _n + 1
    quietly stset followup [fw=wt], failure(failed) id(id) exit(time .3)
    tempfile risk
    kmplot, risksaving("`risk'", replace) timepoints(0 .3) ///
        riskmask(3) riskweight(none) nodraw
    tempname R
    matrix `R' = r(risktable)
    assert `R'[1, 3] == 4 & `R'[1, 4] == 0 & `R'[1, 5] == 0
    assert missing(`R'[2, 3]) & missing(`R'[2, 4]) & missing(`R'[2, 5])
    use "`risk'", clear
    assert _N == 2 & time[2] == .3
    assert at_risk_w[1] == 14 & at_risk_masked[1] == 0
    foreach v in at_risk events censored {
        assert `v'_masked[2] == 1
        assert missing(`v'[2]) & missing(`v'_w[2])
    }
}
_kmqa_record, name("Exact exit masks people and weighted companions") rc(`=_rc')

**# Weight precision
* At t=2.5 only record three remains, one failure and one censoring exit
* have occurred. Each count equals one individual weight, so no sum or
* tolerance can explain a difference of even one double-precision step.
capture noisily {
    clear
    quietly set obs 3
    generate double followup = _n
    generate byte failed = _n == 1
    generate double wt = .30000000000000004
    assert wt > .3 & !missing(wt)
    quietly stset followup [pw=wt], failure(failed)
    tempfile risk
    kmplot, risksaving("`risk'", replace) timepoints(0 2.5) ///
        riskweight(stset) noriskmask nodraw
    tempname R
    matrix `R' = r(risktable)
    forvalues c = 3/5 {
        assert `R'[2, `c'] == wt[1]
    }
    use "`risk'", clear
    assert _N == 2 & time[2] == 2.5
    foreach v in at_risk events censored {
        assert `v'[2] == .30000000000000004 & `v'_w[2] == `v'[2]
    }
}
_kmqa_record, name("Single-record weighted cells retain every bit") rc(`=_rc')

**# Fractional labels
* The first record represents 1,000,000,000.5 and fails at t=1.
* The other three add 2.3 to the at-risk total at this time.
capture noisily {
    clear
    quietly set obs 4
    generate double followup = _n
    generate byte failed = _n < 3
    generate double wt = cond(_n == 1, 1000000000.5, cond(_n == 4, .3, 1))
    quietly stset followup [pw=wt], failure(failed)
    tempfile graph
    kmplot, risktable riskevents timepoints(0 1 4) riskweight(stset) ///
        noriskmask export("`graph'.svg", replace)
    assert r(risktable)[2, 3] == 1000000002.8
    assert r(risktable)[2, 4] == 1000000000.5
    _kmqa_svgtext using "`graph'.svg"
    quietly count if vis & txt == "1,000,000,002.8 (1,000,000,000.5)"
    assert r(N) == 1
}
_kmqa_record, name("Large fractional weights display one decimal") rc(`=_rc')

_kmqa_finish, suite("test_kmplot_risk_edges")
