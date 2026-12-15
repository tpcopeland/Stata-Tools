* test_kmplot_graph_edges.do
* Drawn axes, annotations and quoted labels on truncated curves.
* Author: Timothy P Copeland, Karolinska Institutet
* Created: 2026-12-15

**# Setup
clear all
version 16.0
set varabbrev off
set linesize 255
local qa_dir "`c(pwd)'"
quietly do "`qa_dir'/_kmplot_qa_common.do"
quietly do "`qa_dir'/_kmplot_qa_cifsupport.do"
_kmplot_qa_bootstrap
_kmqa_init

* Each arm loses one of 100 subjects by t=2 and reaches 50 failures much later.
capture program drop _kmge_data
program define _kmge_data
    version 16.0
    clear
    quietly set obs 200
    quietly generate byte g = mod(_n, 2)
    quietly generate double t = _n
    quietly generate byte d = 1
    quietly stset t, failure(d)
end

**# Graph geometry
**## G1 Drawn CI lines and bands put the log-rank annotation inside the same axis
capture noisily {
    _kmge_data
    foreach style in band line {
        tempfile svg
        kmplot, by(g) failure tmax(2) ci cistyle(`style') pvalue ///
            pvaluepos(topright) name(kmge, replace)
        local top = r(ymax)
        local py = r(pvalue_y)
        local ptext "`r(pvalue_text)'"
        graph export "`svg'", as(svg) replace
        preserve
        _kmqa_svgtext using "`svg'"
        quietly summarize y if vis & txt == "`ptext'", meanonly
        display "`style' axis upper limit = `top', p-value y = `py', SVG y = " r(mean)
        local text_y = r(mean)
        assert r(N) == 1
        quietly summarize y if vis & endanc & !missing(real(txt)), meanonly
        local onscreen = r(N) >= 2 & inrange(`text_y', r(min), r(max))
        restore
        assert inrange(`top', .01, .2)
        assert abs(`py' - .95 * `top') < 1e-10
        assert `onscreen'
    }
}
_kmqa_record, name("G1 p-value position excludes CI lines beyond tmax()") rc(`=_rc')

**## G2 Medians past tmax() remain available without widening the graph
capture noisily {
    _kmge_data
    kmplot, by(g) failure tmax(2) median ymax(.1) nodraw name(kmge, replace)
    assert r(median_1) == 100 & r(median_2) == 99
    assert abs(r(ymax) - .1) < 1e-10
    kmplot, by(g) failure tmax(2) median nodraw name(kmge, replace)
    assert inrange(r(ymax), .01 - 1e-10, .02)
}
_kmqa_record, name("G2 hidden medians leave automatic and explicit y limits alone") rc(`=_rc')

**## G3 An explicit upper limit can extend beyond the highest tick
capture noisily {
    _kmge_data
    kmplot, by(g) failure tmax(2) pvalue pvaluepos(topright) ///
        ylabel(0 .01) ymax(.1) name(kmge, replace)
    display "ymax = " r(ymax) ", p-value y = " r(pvalue_y)
    assert abs(r(ymax) - .1) < 1e-10
    assert abs(r(pvalue_y) - .095) < 1e-10
}
_kmqa_record, name("G3 p-value position uses the full explicit y range") rc(`=_rc')

**## G4 A comma in label text does not start the axis suboptions
capture noisily {
    _kmge_data
    tempfile svg
    kmplot, by(g) failure tmax(2) risktable xlabel(0 "Start, here" 1 2) ///
        name(kmge, replace)
    assert "`r(timepoints)'" == "0 1 2"
    graph export "`svg'", as(svg) replace
    _kmqa_svgtext using "`svg'"
    quietly count if vis & txt == "Start, here"
    assert r(N) == 1
}
_kmqa_record, name("G4 the risk table retains quoted x labels containing commas") rc(`=_rc')

**## G5 The risk panel also reserves the width of quoted y labels
capture noisily {
    _kmge_data
    tempfile svg
    kmplot, by(g) risktable ylabel(0 "0,0" .5 "0,5" 1 "1,0") name(kmge, replace)
    assert r(ymax) == 1
    graph export "`svg'", as(svg) replace
    _kmqa_svgtext using "`svg'"
    quietly count if vis & txt == "0,5"
    assert r(N) == 1
}
_kmqa_record, name("G5 the risk table retains quoted y labels containing commas") rc(`=_rc')

**## G6 Many successive steps can round an exact half upward
* guard: expected green on the pre-fix release, red with a fixed 8-epsilon cutoff.
capture noisily {
    clear
    quietly set obs 10000
    quietly generate double t = _n
    quietly generate byte d = _n <= 5000
    quietly stset t, failure(d)
    * No censoring before 5000. The kth failure leaves exactly 10000-k survivors.
    foreach mode in "" "failure" {
        kmplot, median `mode' nodraw name(kmge, replace)
        display "Expected median 5000, observed " r(median_1)
        assert r(median_1) == 5000
    }
}
_kmqa_record, name("G6 preserve an exact half over thousands of KM steps") rc(`=_rc')

capture graph drop kmge
_kmqa_finish, suite("test_kmplot_graph_edges")
