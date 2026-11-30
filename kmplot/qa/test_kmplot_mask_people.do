* test_kmplot_mask_people.do
* kmplot riskmask(): with id(), event and censored cells are masked on the
* number of distinct subjects behind them, not on the number of exit records
* Author: Timothy P Copeland, Karolinska Institutet
* Created: 2026-11-30
*
* Regression for the 2026-11-30 package review, finding 2: one subject's two
* censoring exits (a gap in follow-up) or two failures (multiple-failure data)
* cleared a riskmask(2) threshold that is defined on people.  Each fixture puts
* that subject in group 1 and, as the positive control, two subjects with one
* exit each in group 2.  Expected values are counted by hand from the fixture
* (comments at each fixture); none is taken from kmplot's own output.
* The displayed basis is unchanged: events and censored still count exits.

clear all
version 16.0
set varabbrev off
local qa_dir "`c(pwd)'"
local pkg_dir = regexr("`qa_dir'", "/qa$", "")
quietly do "`qa_dir'/_kmplot_qa_common.do"
quietly do "`qa_dir'/_kmplot_qa_cifsupport.do"
_kmplot_qa_bootstrap
_kmqa_init
global TABTOOLS_set_smallcells ""

**# Guard: the code under test is this package directory's, freshly installed
discard
quietly findfile kmplot.ado
local _fn "`r(fn)'"
display "kmplot.ado resolved to: `_fn'"
assert strpos("`_fn'", "`c(tmpdir)'") == 1 | strpos("`_fn'", "`pkg_dir'") == 1
quietly findfile _kmplot_risktable.ado
local _rfn "`r(fn)'"
display "_kmplot_risktable.ado resolved to: `_rfn'"
quietly checksum "`_rfn'"
local _ck1 = r(checksum)
quietly checksum "`pkg_dir'/_kmplot_risktable.ado"
assert r(checksum) == `_ck1'

**# Fixtures
* input cannot read data lines inside a program; build rows from a string.
capture program drop _kmmp_rows
program define _kmmp_rows
    version 16.0
    syntax , VARS(string) ROWS(string)
    clear
    local n = 0
    local nv : word count `vars'
    while `"`rows'"' != "" {
        gettoken row rows : rows, parse("|")
        if `"`row'"' == "|" continue
        local ++n
        local r_`n' `"`row'"'
    }
    quietly set obs `n'
    foreach v of local vars {
        quietly gen double `v' = .
    }
    forvalues i = 1/`n' {
        local k : word count `r_`i''
        assert `k' == `nv'
        forvalues j = 1/`nv' {
            local v : word `j' of `vars'
            local x : word `j' of `r_`i''
            quietly replace `v' = `x' in `i'
        }
    }
end

* Censoring fixture, cumulative counts at t = 3 (stset ... id(id) time0(t0)):
*   group 1: id 11 censored at 1, re-enters at 1.5, censored at 2 (two exits,
*            one person); ids 12, 13 followed to 5
*            at_risk(3) = 2 (ids 12 13), events = 0, censored = 2 exits / 1 person
*   group 2: id 21 censored at 1, id 22 censored at 2 (one exit each);
*            id 23 fails at 5, id 24 followed to 5
*            at_risk(3) = 2 (ids 23 24), events = 0, censored = 2 exits / 2 people
*   fw: id 11 weight 1, id 21 weight 2 and id 22 dropped (fixture "fw")
capture program drop _kmmp_cens
program define _kmmp_cens
    version 16.0
    syntax , [FW]
    _kmmp_rows, vars(id g t0 t d fw) rows("11 1 0 1 0 1 | 11 1 1.5 2 0 1 | 12 1 0 5 0 1 | 13 1 0 5 0 1 | 21 2 0 1 0 2 | 22 2 0 2 0 1 | 23 2 0 5 1 1 | 24 2 0 5 0 1")
    label define kmmp_g 1 "A" 2 "B", replace
    label values g kmmp_g
    if "`fw'" != "" {
        * group 2's two exits come from one subject of weight 2
        quietly drop if id == 22
        quietly stset t [fw=fw], id(id) time0(t0) failure(d)
    }
    else {
        quietly stset t, id(id) time0(t0) failure(d)
    }
end

* Multiple-failure fixture, cumulative counts at t = 3 (exit(time .)):
*   group 1: id 11 fails at 1 and at 2, followed to 5; ids 12 13 to 5
*            at_risk(3) = 3, events = 2 failures / 1 person, censored = 0
*   group 2: id 21 fails at 1, id 22 fails at 2, both followed to 5; id 23 to 5
*            at_risk(3) = 3, events = 2 failures / 2 people, censored = 0
*   at t = 0 every cell is 3 at risk and 0 events in both groups
capture program drop _kmmp_mfail
program define _kmmp_mfail
    version 16.0
    _kmmp_rows, vars(id g t0 t d) rows("11 1 0 1 1 | 11 1 1 2 1 | 11 1 2 5 0 | 12 1 0 5 0 | 13 1 0 5 0 | 21 2 0 1 1 | 21 2 1 5 0 | 22 2 0 2 1 | 22 2 2 5 0 | 23 2 0 5 0")
    label define kmmp_g 1 "A" 2 "B", replace
    label values g kmmp_g
    quietly stset t, id(id) time0(t0) failure(d) exit(time .)
end

**# P1 censored: one person's two exits are masked; two people's are not
capture noisily {
    _kmmp_cens
    tempfile rs
    kmplot, by(g) risksaving("`rs'", replace) riskmask(2) timepoints(3) nodraw
    assert "`r(riskweight)'" == "none" & r(riskmask) == 2
    tempname R
    matrix `R' = r(risktable)
    matrix list `R'
    assert rowsof(`R') == 2
    * group 1: at_risk 2 shown, events 0 shown, censored (1 person) masked
    assert `R'[1, 1] == 1 & `R'[1, 2] == 3
    assert `R'[1, 3] == 2 & `R'[1, 4] == 0 & missing(`R'[1, 5])
    * group 2 (positive control): censored 2 from 2 people is shown
    assert `R'[2, 1] == 2 & `R'[2, 3] == 2 & `R'[2, 4] == 0 & `R'[2, 5] == 2
    preserve
    use "`rs'", clear
    list, noobs
    assert _N == 2
    assert group == 1 in 1
    assert at_risk == 2 & events == 0 in 1
    assert missing(censored) & missing(censored_w) & censored_masked == 1 in 1
    assert at_risk_w == 2 & events_w == 0 & at_risk_masked == 0 & events_masked == 0 in 1
    assert censored == 2 & censored_w == 2 & censored_masked == 0 in 2
    assert at_risk_masked == 0 & events_masked == 0 in 2
    restore
}
_kmqa_record, name("P1 id() censored: one subject's 2 exits masked (matrix, _w, flag, file); 2 subjects' 2 exits shown") rc(`=_rc')

**# P2 events: one person's two failures are masked; two people's are not
capture noisily {
    _kmmp_mfail
    tempfile rs
    kmplot, by(g) risksaving("`rs'", replace) riskmask(2) timepoints(0 3) nodraw
    tempname R
    matrix `R' = r(risktable)
    matrix list `R'
    assert rowsof(`R') == 4
    * rows: (g1,t0) (g1,t3) (g2,t0) (g2,t3)
    assert `R'[2, 1] == 1 & `R'[2, 2] == 3
    assert `R'[2, 3] == 3 & missing(`R'[2, 4]) & `R'[2, 5] == 0
    * positive control: 2 failures from 2 people shown
    assert `R'[4, 1] == 2 & `R'[4, 3] == 3 & `R'[4, 4] == 2 & `R'[4, 5] == 0
    * time 0: 3 at risk, 0 events, nothing masked
    assert `R'[1, 3] == 3 & `R'[1, 4] == 0 & `R'[3, 3] == 3 & `R'[3, 4] == 0
    preserve
    use "`rs'", clear
    list, noobs
    assert _N == 4
    assert group == 1 & time == 3 in 2
    assert at_risk == 3 & censored == 0 in 2
    assert missing(events) & missing(events_w) & events_masked == 1 in 2
    assert at_risk_w == 3 & censored_w == 0 & at_risk_masked == 0 & censored_masked == 0 in 2
    assert events == 2 & events_w == 2 & events_masked == 0 in 4
    assert at_risk_masked == 0 & censored_masked == 0 in 4
    quietly count if inlist(time, 0) & (at_risk != 3 | events != 0 | at_risk_masked | events_masked | censored_masked)
    assert r(N) == 0
    restore
}
_kmqa_record, name("P2 multiple failures: one subject's 2 failures masked (matrix, _w, flag, file); 2 subjects' shown") rc(`=_rc')

**# P3 drawn cell: the riskevents label prints <2 for one person's 2 failures
capture noisily {
    _kmmp_mfail
    tempfile sv
    kmplot, by(g) risktable riskevents riskmask(2) timepoints(0 3) ///
        xlabel(0 3) name(kmmp3, replace)
    graph export "`sv'.svg", name(kmmp3) as(svg) replace
    _kmqa_svgtext using "`sv'.svg"
    list txt if vis & midanc, noobs
    * group 1 at 3: "3 (<2)"; group 2 at 3: "3 (2)"; both groups at 0: "3 (0)"
    quietly count if vis & txt == "3 (<2)"
    assert r(N) == 1
    quietly count if vis & txt == "3 (2)"
    assert r(N) == 1
    quietly count if vis & txt == "3 (0)"
    assert r(N) == 2
    graph drop kmmp3
}
_kmqa_record, name("P3 drawn table: 3 (<2) for the one-subject cell, 3 (2) for the two-subject control") rc(`=_rc')

**# P4 drawn cell, censoring fixture: masking censored leaves the drawn N (E) intact
capture noisily {
    _kmmp_cens
    tempfile sv
    kmplot, by(g) risktable riskevents riskmask(2) timepoints(0 3) ///
        xlabel(0 3) name(kmmp4, replace)
    graph export "`sv'.svg", name(kmmp4) as(svg) replace
    _kmqa_svgtext using "`sv'.svg"
    list txt if vis & midanc, noobs
    * t = 0: g1 3 at risk (11 12 13), g2 4 (21-24); t = 3: 2 at risk in each
    quietly count if vis & txt == "3 (0)"
    assert r(N) == 1
    quietly count if vis & txt == "4 (0)"
    assert r(N) == 1
    quietly count if vis & txt == "2 (0)"
    assert r(N) == 2
    quietly count if vis & strpos(txt, "<2")
    assert r(N) == 0
    graph drop kmmp4
}
_kmqa_record, name("P4 drawn table (censoring fixture): at-risk/events cells unchanged, nothing spuriously masked") rc(`=_rc')

**# P5 fweights + id(): stset basis masks on weighted subjects, none on subjects
* group 1: id 11 (fw 1) two exits -> censored sum 2, weighted subjects 1: masked
* group 2: id 21 (fw 2) one exit -> censored sum 2, weighted subjects 2: shown
*          (frequency weights are counts of people, as documented)
* riskweight(none): group 1 shows 2 exit records from 1 subject: masked;
*          group 2 shows 1 exit record from 1 subject: masked
capture noisily {
    _kmmp_cens, fw
    tempname R
    tempfile rs
    kmplot, by(g) risksaving("`rs'", replace) riskmask(2) timepoints(3) nodraw
    assert "`r(riskweight)'" == "stset"
    matrix `R' = r(risktable)
    matrix list `R'
    assert `R'[1, 3] == 2 & missing(`R'[1, 5])
    assert `R'[2, 3] == 2 & `R'[2, 5] == 2
    preserve
    use "`rs'", clear
    assert missing(censored) & missing(censored_w) & censored_masked == 1 in 1
    assert censored == 2 & censored_w == 2 & censored_masked == 0 in 2
    restore
    kmplot, by(g) riskweight(none) risksaving("`rs'", replace) riskmask(2) timepoints(3) nodraw
    assert "`r(riskweight)'" == "none"
    matrix `R' = r(risktable)
    matrix list `R'
    * at risk at 3: subjects 12 13 / 23 24
    assert `R'[1, 3] == 2 & `R'[2, 3] == 2
    assert missing(`R'[1, 5])
    assert missing(`R'[2, 5])
    preserve
    use "`rs'", clear
    list, noobs
    assert missing(censored) & missing(censored_w) & censored_masked == 1
    assert at_risk == 2 & at_risk_masked == 0
    restore
}
_kmqa_record, name("P5 fweights+id(): stset basis judged on weighted subjects; none basis on subjects") rc(`=_rc')

**# P6 without riskmask(): the displayed basis still counts exits, not subjects
capture noisily {
    _kmmp_cens
    tempname R
    kmplot, by(g) riskevents risktable timepoints(3) nodraw
    matrix `R' = r(risktable)
    assert `R'[1, 5] == 2 & `R'[2, 5] == 2
    _kmmp_mfail
    kmplot, by(g) risktable timepoints(3) nodraw
    matrix `R' = r(risktable)
    assert `R'[1, 4] == 2 & `R'[2, 4] == 2
}
_kmqa_record, name("P6 unmasked: censored and events still count exits (2 from one subject), unchanged basis") rc(`=_rc')

_kmqa_finish, suite("test_kmplot_mask_people")
