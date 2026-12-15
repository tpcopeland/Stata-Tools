* test_kmplot_domains.do
* Graph, inference and count options on a known survival curve
* Author: Timothy P Copeland, Karolinska Institutet
* Created: 2026-12-15

clear all
version 16.0
set varabbrev off
set linesize 255
quietly do "_kmplot_qa_common.do"
quietly do "_kmplot_qa_cifsupport.do"
_kmplot_qa_bootstrap
quietly do "_qa_metamorphic.do"
_kmqa_init

* Each group has two subjects. Only group 1 has a failure by t=1.
capture program drop _km_domain_data
program define _km_domain_data
    version 16.0
    clear
    quietly set obs 4
    quietly generate byte t = _n
    quietly generate byte arm = 2 - mod(_n,2)
    quietly generate byte d = (_n <= 2)
    quietly stset t, failure(d)
end

capture program drop _km_domain_truth
program define _km_domain_truth
    version 16.0
    tempname L
    matrix `L' = r(landmarks)
    assert r(N) == 4 & r(n_groups) == 2 & rowsof(`L') == 2
    assert `L'[1,3] == .5 & `L'[2,3] == 1
    if r(ci) {
        assert inrange(`L'[1,4], 0, .5) & inrange(`L'[1,5], .5, 1)
        assert missing(`L'[2,4]) & missing(`L'[2,5])
    }
end

capture noisily {
    _km_domain_data
    * expect: REFUSED
    qa_option_domain, command(kmplot, by(arm) landmark(1) ci cistyle(@v@) nodraw) ///
        inside(band line) outside(bars) check(_km_domain_truth)
    assert r(n_cells) == 3 & strpos(r(cells), "bars:outside:198")
    * expect: REFUSED
    qa_option_domain, command(kmplot, by(arm) landmark(1) ci citransform(@v@) nodraw) ///
        inside(loglog log plain) outside(logit) check(_km_domain_truth)
    assert r(n_cells) == 4 & strpos(r(cells), "logit:outside:198")
    qa_option_effect, command(kmplot, by(arm) landmark(1) ci citransform(@v@) nodraw) ///
        values(loglog log plain) returns(r(landmarks))
}
_kmqa_record, name("Interval styles, transformations and bounds") rc(`=_rc')

capture noisily {
    _km_domain_data
    * expect: REFUSED
    qa_option_domain, command(kmplot, by(arm) landmark(1) pvalue pvaluepos(@v@) nodraw) ///
        inside(topleft topright bottomleft bottomright) outside(center) check(_km_domain_truth)
    assert r(n_cells) == 5 & strpos(r(cells), "center:outside:198")
    * expect: REFUSED
    qa_option_domain, command(kmplot, by(arm) landmark(1) legendpos(@v@) nodraw) ///
        inside(auto topleft topright bottomleft bottomright) outside(center) check(_km_domain_truth)
    assert r(n_cells) == 6 & strpos(r(cells), "center:outside:198")
}
_kmqa_record, name("Legend and p-value positions") rc(`=_rc')

capture noisily {
    _km_domain_data
    * expect: REFUSED
    qa_option_domain, command(kmplot, by(arm) landmark(1) ymax(@v@) nodraw) ///
        inside(1 1.1) outside(0 .99) check(_km_domain_truth)
    assert r(n_cells) == 4 & strpos(r(cells), ".99:outside:198")
    * expect: REFUSED
    qa_option_domain, command(kmplot, by(arm) landmark(1) tmax(@v@) nodraw) ///
        inside(.5 2) outside(-1 0) check(_km_domain_truth)
    assert r(n_cells) == 4 & strpos(r(cells), "0:outside:198")
    kmplot, by(arm) landmark(1) ci level(90) ciopacity(30) median ///
        medianformat(%7.2f) lwidth(thin) aspectratio(.7) nodraw
    assert r(level) == 90 & r(median_1) == 1 & r(median_2) == 2
    _km_domain_truth
}
_kmqa_record, name("Axis limits preserve the analytical sample") rc(`=_rc')

capture noisily {
    _km_domain_data
    quietly generate byte w = 3
    quietly stset t [fw=w], failure(d)
    tempfile risk
    * expect: REFUSED
    qa_option_domain, command(kmplot, by(arm) landmark(1) risksaving("`risk'", replace) ///
        noriskmask timepoints(1) riskweight(@v@) nodraw) ///
        inside(none stset) outside(freq) check(_km_domain_truth)
    assert r(n_cells) == 3 & strpos(r(cells), "freq:outside:198")
    kmplot, by(arm) landmark(1) risktable riskcompact timepoints(1) noriskmask nodraw
    tempname R
    matrix `R' = r(risktable)
    assert `R'[1,3] == 6 & `R'[1,4] == 3 & `R'[2,4] == 0
}
_kmqa_record, name("Risk count bases and frequency replication") rc(`=_rc')

_kmqa_finish, suite("test_kmplot_domains")
