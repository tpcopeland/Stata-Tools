* test_kmplot_saved_files.do
* saving() and risksaving() files: path validation before any side effect,
* one file per output, dataset-level metadata, and the row contract
* Author: Timothy P Copeland, Karolinska Institutet
* Created: 2026-10-20

clear all
version 16.0
set varabbrev off
local qa_dir "`c(pwd)'"
quietly do "`qa_dir'/_kmplot_qa_common.do"
quietly do "`qa_dir'/_kmplot_qa_cifsupport.do"
_kmplot_qa_bootstrap
_kmqa_init
global TABTOOLS_set_smallcells ""

* A sentinel dataset (one row, keep == 4711) stands in for a file the user
* already has; a refused call must leave it as it was.
capture program drop _kmsf_sentinel
program define _kmsf_sentinel
    version 16.0
    args path
    preserve
    clear
    quietly set obs 1
    quietly generate long keep = 4711
    quietly save `"`path'"', replace
    restore
end
capture program drop _kmsf_sentinel_ok
program define _kmsf_sentinel_ok
    version 16.0
    args path
    preserve
    use `"`path'"', clear
    assert _N == 1
    confirm variable keep
    assert keep == 4711
    restore
end

local work "`c(tmpdir)'/kmplot_saved_files_`c(current_time)'"
local work = subinstr("`work'", ":", "", .)
capture mkdir "`work'"

**## F1 saving() and risksaving() naming one file is refused before anything is written
capture noisily {
    sysuse cancer, clear
    quietly stset studytime, failure(died)
    foreach pair in "same.dta same.dta" "same same.dta" "./same.dta same" "sub/../same.dta same.dta" {
        gettoken p1 p2 : pair
        local p2 = strtrim("`p2'")
        capture erase "`work'/same.dta"
        _kmqa_expect, rc(198) ///
            cmd(kmplot, by(drug) saving(`work'/`p1', replace) risksaving(`work'/`p2', replace) nodraw) ///
            text("same file")
        capture confirm file "`work'/same.dta"
        assert _rc != 0
        * an existing file of that name survives the refusal
        _kmsf_sentinel "`work'/same.dta"
        _kmqa_expect, rc(198) ///
            cmd(kmplot, by(drug) saving(`work'/`p1', replace) risksaving(`work'/`p2', replace) nodraw) ///
            text("same file")
        _kmsf_sentinel_ok "`work'/same.dta"
    }
    * distinct files are both written
    kmplot, by(drug) saving("`work'/c1", replace) risksaving("`work'/r1", replace) nodraw
    local ntp = r(n_timepoints)
    assert `ntp' > 0 & `ntp' < .
    use "`work'/c1", clear
    assert _N == 48 + 3
    confirm variable estimate anchor
    use "`work'/r1", clear
    assert _N == 3 * `ntp'
    confirm variable at_risk events censored
    assert at_risk[1] == 20
}
_kmqa_record, name("F1 saving() and risksaving() on one file: r(198), nothing written") rc(`=_rc')

**## F2 invalid saving()/risksaving() paths are refused before the graph is drawn or exported
capture noisily {
    sysuse cancer, clear
    quietly stset studytime, failure(died)
    capture graph drop _all
    capture erase "`work'/side.png"
    _kmqa_expect, rc(198) ///
        cmd(kmplot, by(drug) export(`work'/side.png, replace) saving(`work'/bad;path.dta, replace)) ///
        text("saving()")
    capture confirm file "`work'/side.png"
    assert _rc != 0
    capture graph describe kmplot
    assert _rc != 0
    _kmqa_expect, rc(198) ///
        cmd(kmplot, by(drug) export(`work'/side.png, replace) risksaving(`work'/r.dta, rep)) ///
        text("risksaving()")
    capture confirm file "`work'/side.png"
    assert _rc != 0
    capture graph describe kmplot
    assert _rc != 0
    * an unsafe export() path is also refused before drawing
    _kmqa_expect, rc(198) cmd(kmplot, by(drug) export(`work'/bad;x.png, replace)) text("export()")
    capture graph describe kmplot
    assert _rc != 0
    * the refused calls left the data as they were
    assert _N == 48
    assert "`: char _dta[st_bt]'" == "studytime"
}
_kmqa_record, name("F2 path errors precede the graph and the export") rc(`=_rc')

**## F3 saved files carry no source-dataset metadata
capture noisily {
    sysuse cancer, clear
    label data "Restricted source data"
    notes _dta: confidential note
    notes studytime: variable note
    label define srcdx 1 "secret code"
    char _dta[source_owner] "registry"
    quietly stset studytime, failure(died)
    kmplot, by(drug) risktable saving("`work'/c3", replace) risksaving("`work'/r3", replace) nodraw
    foreach f in c3 r3 {
        use "`work'/`f'", clear
        assert `"`: data label'"' == ""
        local dchars : char _dta[]
        assert `"`dchars'"' == ""
        foreach v of varlist _all {
            local vchars : char `v'[]
            assert `"`vchars'"' == ""
        }
        quietly label dir
        assert `"`r(names)'"' == ""
        * the file is not mistaken for stset data
        capture st_is 2 analysis
        assert _rc != 0
    }
    * the variables and their labels are kept
    use "`work'/c3", clear
    confirm variable group group_label time estimate se lower upper censor anchor
    assert `"`: variable label estimate'"' == "KM survival or cumulative failure estimate"
}
_kmqa_record, name("F3 saved files: no data label, notes, characteristics or value labels") rc(`=_rc')

**## F4 curve file row contract: one row per analysis record plus one anchor per group
capture noisily {
    sysuse cancer, clear
    quietly stset studytime, failure(died)
    quietly count if _st == 1
    local nrec = r(N)
    quietly tab drug
    local ngrp = r(r)
    * two deaths at time 1 in one group: tied times repeat
    quietly count if studytime == 1 & died == 1 & drug == 1
    local ties1 = r(N)
    assert `ties1' == 2
    kmplot, by(drug) saving("`work'/c4", replace) nodraw
    use "`work'/c4", clear
    assert _N == `nrec' + `ngrp'
    quietly count if anchor == 1
    assert r(N) == `ngrp'
    quietly count if group == 1 & time == 1
    assert r(N) == `ties1'
}
_kmqa_record, name("F4 saving(): records plus anchors, tied times repeat (documented)") rc(`=_rc')

**## F5 export() and saving()/risksaving() naming one file are refused before anything is written
* Through 1.0.2 only saving() and risksaving() were compared, so the curve
* dataset replaced the exported graph at rc 0, also through an implicit .dta.
capture noisily {
    sysuse cancer, clear
    quietly stset studytime, failure(died)
    * same literal name; an existing file there keeps its content
    _kmsf_sentinel "`work'/eq.svg"
    capture graph drop _all
    _kmqa_expect, rc(198) ///
        cmd(kmplot, by(drug) export(`work'/eq.svg, replace) saving(`work'/eq.svg, replace)) ///
        text("export() and saving() name the same file")
    _kmsf_sentinel_ok "`work'/eq.svg"
    capture graph describe kmplot
    assert _rc != 0
    * saving() adds .dta to a name without an extension; export() does not
    _kmsf_sentinel "`work'/eq2.dta"
    _kmqa_expect, rc(198) ///
        cmd(kmplot, by(drug) export(`work'/eq2.dta, as(svg) replace) saving(`work'/eq2, replace)) ///
        text("export() and saving() name the same file")
    _kmsf_sentinel_ok "`work'/eq2.dta"
    * export() against risksaving()
    _kmsf_sentinel "`work'/eq3.dta"
    _kmqa_expect, rc(198) ///
        cmd(kmplot, by(drug) export(`work'/eq3.dta, as(svg) replace) risksaving(`work'/eq3, replace)) ///
        text("export() and risksaving() name the same file")
    _kmsf_sentinel_ok "`work'/eq3.dta"
    * a relative and an absolute spelling of one file
    local here "`c(pwd)'"
    quietly cd "`work'"
    capture noisily _kmqa_expect, rc(198) ///
        cmd(kmplot, by(drug) export(eq4.svg, replace) saving(`work'/eq4.svg, replace)) ///
        text("same file")
    local rc_rel = _rc
    quietly cd "`here'"
    assert `rc_rel' == 0
    * positive control: one stem, two files
    capture erase "`work'/ok.svg"
    capture erase "`work'/ok.dta"
    kmplot, by(drug) export("`work'/ok.svg", replace) saving("`work'/ok", replace)
    assert `"`r(export)'"' == "`work'/ok.svg"
    capture graph drop _all
    use "`work'/ok", clear
    confirm variable estimate anchor
    assert _N == 48 + 3
    _kmplot_assert_file_contains using "`work'/ok.svg", pattern("<svg")
}
_kmqa_record, name("F5 export() vs saving()/risksaving(): same file refused, existing content kept") rc(`=_rc')

**## F6 a directory reached through a symbolic link is the same directory
capture noisily {
    if "`c(os)'" == "Unix" {
        sysuse cancer, clear
        quietly stset studytime, failure(died)
        capture mkdir "`work'/figs"
        shell rm -f "`work'/alias" && ln -s figs "`work'/alias"
        _kmsf_sentinel "`work'/figs/run.dta"
        * the link resolves to the directory: writing through it reaches figs
        _kmsf_sentinel_ok "`work'/alias/run.dta"
        _kmqa_expect, rc(198) ///
            cmd(kmplot, by(drug) saving(`work'/figs/run, replace) risksaving(`work'/alias/run.dta, replace) nodraw) ///
            text("saving() and risksaving() name the same file")
        _kmsf_sentinel_ok "`work'/figs/run.dta"
        _kmqa_expect, rc(198) ///
            cmd(kmplot, by(drug) export(`work'/alias/run.dta, as(svg) replace) saving(`work'/figs/run, replace)) ///
            text("export() and saving() name the same file")
        _kmsf_sentinel_ok "`work'/figs/run.dta"
        * a path that leaves the link with .. is resolved physically
        _kmqa_expect, rc(198) ///
            cmd(kmplot, by(drug) saving(`work'/alias/../figs/run, replace) risksaving(`work'/figs/run.dta, replace) nodraw) ///
            text("same file")
        _kmsf_sentinel_ok "`work'/figs/run.dta"
        * positive controls: different names through the link; names that
        * differ only in case are two files on this file system
        kmplot, by(drug) saving("`work'/figs/c6", replace) risksaving("`work'/alias/r6", replace) nodraw
        use "`work'/figs/c6", clear
        confirm variable estimate anchor
        use "`work'/figs/r6", clear
        confirm variable at_risk events censored
        sysuse cancer, clear
        quietly stset studytime, failure(died)
        kmplot, by(drug) saving("`work'/Case6", replace) risksaving("`work'/case6", replace) nodraw
        use "`work'/Case6", clear
        confirm variable estimate
        use "`work'/case6", clear
        confirm variable at_risk
        shell rm -f "`work'/alias"
    }
    else display as text "F6 skipped: symbolic links are a Unix test"
}
_kmqa_record, name("F6 saving()/risksaving()/export() through a linked directory refused; distinct names kept") rc(`=_rc')

_kmqa_finish, suite("test_kmplot_saved_files")
