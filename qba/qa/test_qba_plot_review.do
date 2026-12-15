* test_qba_plot_review.do -- grid boundaries, visible references and graph ownership
* Package: qba
* Run from qba/qa with stata-mp -b do test_qba_plot_review.do

clear all
version 16.0
do "_qba_qa_common.do"
_qba_qa_bootstrap, isolated
local orig_plus `"`r(orig_plus)'"'
local orig_personal `"`r(orig_personal)'"'
local plusdir `"`r(plusdir)'"'
local personaldir `"`r(personaldir)'"'
local tests = 0
local fail = 0
tempfile outdir
mkdir "`outdir'"

**# Exact zero cells and their positive neighbors
* 10 of 100 positives can all be false positives at Sp=.9. Exactly
* the Sp=.9 column is infeasible, for both orientations of this table.
foreach route in tornado tipping {
    foreach type in exposure outcome {
        local ++tests
        capture noisily {
            clear
            set obs 1
            generate double marker = 91
            local cells "a(10) b(90) c(30) d(70)"
            if "`type'" == "outcome" local cells "a(10) b(30) c(90) d(70)"
            local sweep "base_se(.8)"
            local expected = 1
            if "`route'" == "tipping" {
                local sweep "param2(se) range2(.4 1)"
                local expected = 4
            }
            qba_plot, `route' `cells' type(`type') steps(4) ///
                param1(sp) range1(.9 1) `sweep'
            assert "`r(plot_type)'" == "`route'" & r(n_missing) == `expected'
            assert _N == 1 & marker == 91
        }
        if _rc {
            local ++fail
            display as error "FAIL: `route' `type' zero-cell boundary"
        }
    }
}

**# Tiny positive relative risks at prevalence one
foreach route in tornado tipping {
    local ++tests
    capture noisily {
        clear
        local sweep "base_rrcd(1e-20)"
        if "`route'" == "tipping" local sweep "param2(rrcd) range2(1e-20 1)"
        qba_plot, `route' a(10) b(20) c(30) d(40) steps(3) ///
            param1(p0) range1(0 1) `sweep'
        assert "`r(plot_type)'" == "`route'" & r(n_missing) == 0
    }
    if _rc {
        local ++fail
        display as error "FAIL: `route' tiny relative risk"
    }
}

**# Only a real replace option may overwrite a named graph
local ++tests
capture noisily {
    clear
    local args "tornado a(10) b(20) c(30) d(40) param1(p1) range1(0 1) steps(3)"
    qba_plot, `args' name(review_keep) title("Original heading")
    capture qba_plot, `args' name(review_keep) title("name(fake, replace)")
    local rc = _rc
    local plot_type "`r(plot_type)'"
    quietly graph describe review_keep
    assert strpos(`"`r(command)'"', "Original heading") > 0
    assert `rc' != 0 & "`plot_type'" == "tornado"
}
if _rc {
    local ++fail
    display as error "FAIL: title text replaced a named graph"
}
capture graph drop review_keep

**# Distribution references outside the corrected data must be visible
local ++tests
capture noisily {
    clear
    set obs 30
    generate double corrected_or = 10 + _n / 100
    tempfile mc
    save "`mc'"
    local svg "`outdir'/dist.svg"
    qba_plot, distribution using("`mc'") observed(22) saving("`svg'") replace
    * Stata can write the reference strokes outside the SVG viewport.
    * Inspect their coordinates as well as their colors.
    tempname fh
    file open `fh' using "`svg'", read text
    local width .
    local red .
    local gray .
    local green .
    file read `fh' line
    while r(eof) == 0 {
        if regexm(`"`macval(line)'"', "viewBox=" + char(34) + "0 0 ([0-9.]+)") {
            local width = real(regexs(1))
        }
        if regexm(`"`macval(line)'"', "x1=" + char(34) + "([-0-9.]+)") {
            local xpos = real(regexs(1))
            if strpos(`"`macval(line)'"', "stroke:#FF0000;") local red = `xpos'
            if strpos(`"`macval(line)'"', "stroke:#606060;stroke-width:12.96") local gray = `xpos'
            if strpos(`"`macval(line)'"', "stroke:#00963C;") local green = `xpos'
        }
        file read `fh' line
    }
    file close `fh'
    display "Reference x coordinates (`gray', `green', `red') in width `width'"
    assert !missing(`width', `gray', `green', `red')
    assert 0 < `gray' & `gray' < `green' & `green' < `red' & `red' < `width'
}
if _rc {
    local ++fail
    display as error "FAIL: missing distribution reference lines"
}
capture erase "`svg'"

**# Graph-only replacement must respect ownership of an export file
local ++tests
capture noisily {
    clear
    local outfile "`outdir'/owned.svg"
    tempname fh
    file open `fh' using "`outfile'", write text
    file write `fh' "original file" _n
    file close `fh'
    capture qba_plot, tornado a(10) b(20) c(30) d(40) param1(p1) range1(0 1) ///
        steps(3) name(review_file, replace) title("do replace me") saving("`outfile'")
    local rc = _rc
    _qba_qa_assert_file_equals using "`outfile'", text("original file")
    assert `rc' == 602
}
if _rc {
    local ++fail
    display as error "FAIL: graph replace and quoted text overwrote an export"
}
capture erase "`outfile'"
capture graph drop review_file

**# Adjacent positive specificity must survive option and range parsing
foreach source in baseline range {
    local ++tests
    capture noisily {
        clear
        local sweep "param1(se) range1(.6 .8) base_sp(.9000000000000001)"
        if "`source'" == "range" {
            local sweep "param1(sp) range1(.9000000000000001 1) base_se(.8)"
        }
        qba_plot, tornado a(10) b(90) c(30) d(70) steps(3) `sweep'
        assert r(n_missing) == 0
        serset use, clear
        sort param_value
        assert _N == 3 & corrected[1] > 0 & corrected[1] < 1e-13
        if "`source'" == "range" assert param_value[1] == .9000000000000001
    }
    if _rc {
        local ++fail
        display as error "FAIL: adjacent positive `source' specificity"
    }
}

**# At RRcd=1 every tile is tied with the observed estimate
local ++tests
capture noisily {
    clear
    local tiles "`outdir'/tiles.svg"
    qba_plot, tipping a(20) b(10) c(10) d(20) steps(3) ///
        param1(p1) range1(0 1) param2(p0) range2(0 1) base_rrcd(1) ///
        saving("`tiles'")
    assert r(n_missing) == 0
    _qba_qa_assert_file_contains using "`tiles'", pattern("At or below observed")
}
if _rc {
    local ++fail
    display as error "FAIL: tied tipping points labeled as below observed"
}
capture erase "`tiles'"

**# Literal filenames must not select an expanded file or export destination
do "_qa_hostile.do"
qa_hostile_strings
local names "`r(names)'"
foreach action in using saving {
    local ++tests
    capture noisily {
        clear
        set obs 10
        generate double corrected_rr = 1 + _n / 10
        mata: st_local("stem",st_local("outdir")+"/v2."+st_global("QA_HS_COMMA")+st_global("QA_HS_UNICODE")+st_global("QA_HS_DOLLAR"))
        mata: st_local("expanded",subinstr(st_local("stem"),char(36)+"QA_HS_GLB",st_global("QA_HS_GLB")))
        if "`action'" == "using" {
            save `"`macval(stem)'.dta"'
            rename corrected_rr corrected_or
            save `"`macval(expanded)'.dta"'
            qba_plot, distribution using(`"`macval(stem)'.dta"') observed(1.3)
            assert "`r(measure)'" == "RR"
        }
        else {
            qba_plot, tornado a(20) b(10) c(10) d(20) steps(3) ///
                param1(p1) range1(0 1) saving(`"`macval(stem)'.svg"') replace
            mata: assert(fileexists(st_local("stem")+".svg"))
            mata: assert(!fileexists(st_local("expanded")+".svg"))
        }
    }
    if _rc {
        local ++fail
        display as error "FAIL: literal `action' path"
    }
    foreach path in stem expanded {
        foreach ext in dta svg {
            mata: unlink(st_local("`path'")+".`ext'")
        }
    }
}
foreach g in `names' QA_HS_GLB {
    macro drop `g'
}

**# Named plots must preserve the caller's default graph and export the new one
foreach route in tornado tipping distribution {
    local ++tests
    capture noisily {
        clear
        set obs 10
        generate double corrected_rr = 1 + _n / 10
        tempfile draws
        save "`draws'"
        twoway scatter corrected_rr corrected_rr, title("Caller graph")
        local args "a(20) b(10) c(10) d(20) steps(3) param1(p1) range1(0 1)"
        if "`route'" == "tipping" local args "`args' param2(p0) range2(0 1)"
        if "`route'" == "distribution" local args `"using("`draws'") observed(1.3)"'
        local file "`outdir'/`route'.v2.svg"
        qba_plot, `route' `args' title("New `route'") name(review_named) saving("`file'")
        _qba_qa_assert_file_contains using "`file'", pattern("New `route'")
        quietly graph describe Graph
        assert strpos(`"`r(command)'"', "Caller graph") > 0
        quietly graph describe review_named
        assert strpos(`"`r(command)'"', "New `route'") > 0
    }
    if _rc {
        local ++fail
        display as error "FAIL: `route' displaced the default graph"
    }
    capture graph drop review_named
    capture erase "`file'"
}

**# At perfect sensitivity, the determinant is exactly the specificity
foreach route in tornado tipping {
    local ++tests
    capture noisily {
        clear
        local sweep "base_se(1)"
        if "`route'" == "tipping" local sweep "param2(se) range2(.9 1)"
        qba_plot, `route' a(1e20) b(1) c(1e20) d(1) steps(3) ///
            param1(sp) range1(1e-19 3e-19) `sweep'
        local expected = cond("`route'" == "tornado", 0, 6)
        assert "`r(measure)'" == "OR" & r(n_missing) == `expected'
    }
    if _rc {
        local ++fail
        display as error "FAIL: `route' with perfect sensitivity and tiny specificity"
    }
}

**# Scaling all four counts cannot change a balanced table's odds ratio
foreach scale in 1e-200 1e200 {
    foreach route in tornado tipping {
        local ++tests
        capture noisily {
            clear
            local args "param1(sela) range1(.5 1)"
            if "`route'" == "tipping" {
                local args "param1(p1) range1(0 1) param2(p0) range2(0 1)"
            }
            qba_plot, `route' a(`scale') b(`scale') c(`scale') d(`scale') steps(3) `args'
            assert "`r(measure)'" == "OR" & r(n_missing) == 0
            if "`route'" == "tornado" {
                serset use, clear
                assert _N == 3
                assert !missing(corrected) & abs(corrected - 1 / param_value) < 1e-12
            }
        }
        if _rc {
            local ++fail
            display as error "FAIL: `route' scale invariance at `scale'"
        }
    }
}

**# Equal exposed and unexposed risks give RR=1 even at extreme scales
foreach cells in "a(1e-200) b(1e-200) c(1e200) d(1e200)" ///
    "a(6e307) b(6e307) c(6e307) d(6e307)" {
    foreach route in tornado tipping {
        local ++tests
        capture noisily {
            clear
            local args "param1(sela) range1(.9 1)"
            if "`route'" == "tipping" {
                local args "param1(p1) range1(0 1) param2(p0) range2(0 1) base_rrcd(1)"
            }
            qba_plot, `route' `cells' measure(RR) steps(3) `args'
            assert "`r(measure)'" == "RR" & r(n_missing) == 0
            if "`route'" == "tornado" {
                serset use, clear
                sort param_value
                assert _N == 3 & param_value[3] == 1
                assert !missing(corrected[3]) & abs(corrected[3] - 1) < 1e-12
            }
        }
        if _rc {
            local ++fail
            display as error "FAIL: `route' RR identity with `cells'"
        }
    }
}

**# Export and graph names must refer to the rendered plot
foreach route in tornado tipping distribution {
    foreach condition in nodraw collision {
        local ++tests
        local file "`outdir'/`condition'-`route'.svg"
        capture noisily {
            clear
            set obs 10
            generate double corrected_rr = 1 + _n / 10
            tempfile draws
            save "`draws'"
            twoway scatter corrected_rr corrected_rr, title("Caller graph")
            twoway scatter corrected_rr corrected_rr, name(review_owned) title("Owned graph")
            local args "a(20) b(10) c(10) d(20) steps(3) param1(p1) range1(0 1)"
            if "`route'" == "tipping" local args "`args' param2(p0) range2(0 1)"
            if "`route'" == "distribution" local args `"using("`draws'") observed(1.3)"'
            local graph_opts "name(review_owned)"
            if "`condition'" == "nodraw" local graph_opts "nodraw name(review_hidden)"
            capture qba_plot, `route' `args' `graph_opts' ///
                title("New `route'") saving("`file'")
            local rc = _rc
            local plot_type "`r(plot_type)'"
            local expected_rc = cond("`condition'" == "nodraw", 693, 110)
            mata: assert(!fileexists(st_local("file")))
            assert `rc' == `expected_rc' & "`plot_type'" == "`route'"
            quietly graph describe Graph
            assert strpos(`"`r(command)'"', "Caller graph") > 0
            quietly graph describe review_owned
            assert strpos(`"`r(command)'"', "Owned graph") > 0
            if "`condition'" == "nodraw" {
                quietly graph describe review_hidden
                assert strpos(`"`r(command)'"', "New `route'") > 0
            }
        }
        if _rc {
            local ++fail
            display as error "FAIL: `route' export with `condition'"
        }
        capture graph drop review_owned
        capture graph drop review_hidden
        capture erase "`file'"
    }
}

**# Title and note text must survive Stata's graph parser literally
local ++tests
local file "`outdir'/graph-text.svg"
capture noisily {
    clear
    global QBA_PLOT_REVIEW_TEXT "expanded"
    local review_local "changed"
    mata: st_local("label", char(36)+"QBA_PLOT_REVIEW_TEXT "+char(96)+"review_local"+char(39))
    qba_plot, tornado a(20) b(10) c(10) d(20) steps(3) param1(p1) range1(0 1) ///
        title(`"Literal title `macval(label)'"') note(`"Literal note `macval(label)'"') ///
        saving("`file'")
    local svg_text = fileread("`file'")
    mata: assert(strpos(st_local("svg_text"), "Literal title "+st_local("label")) > 0)
    mata: assert(strpos(st_local("svg_text"), "Literal note "+st_local("label")) > 0)
}
if _rc {
    local ++fail
    display as error "FAIL: graph title and note changed literal text"
}
capture macro drop QBA_PLOT_REVIEW_TEXT
capture erase "`file'"

**# Sparse parameter indices and invalid explicit baselines are refused
foreach opts in "param3(p1) range3(0 1)" "base_se(-100)" "base_p1(1.2)" "base_rrcd(.a)" {
    local ++tests
    capture noisily {
        clear
        capture qba_plot, tornado a(20) b(10) c(10) d(20) steps(3) ///
            param1(sela) range1(.9 1) `opts'
        assert _rc == 198
    }
    if _rc {
        local ++fail
        display as error "FAIL: tornado accepted or misclassified `opts'"
    }
}

**# Ratio distributions may include zero; negative draws are invalid
foreach value in 0 -1 {
    local ++tests
    capture noisily {
        clear
        set obs 4
        generate double corrected_rr = cond(_n == 1, `value', _n)
        tempfile draws
        save "`draws'"
        capture qba_plot, distribution using("`draws'") observed(2)
        local rc = _rc
        if `value' == 0 assert `rc' == 0 & "`r(measure)'" == "RR"
        else assert `rc' == 198
    }
    if _rc {
        local ++fail
        display as error "FAIL: ratio distribution containing `value'"
    }
}

**# One usable draw is a point mass, including for a negative coefficient
local ++tests
local file "`outdir'/point-mass.svg"
capture noisily {
    clear
    set obs 3
    generate double corrected_coefficient = -1.5 in 1
    replace corrected_coefficient = .a in 2
    tempfile draws
    save "`draws'"
    qba_plot, distribution using("`draws'") observed(-2) saving("`file'")
    assert "`r(measure)'" == "coefficient"
    _qba_qa_assert_file_contains using "`file'", pattern("Probability mass")
    serset use, clear
    assert _N == 1
}
if _rc {
    local ++fail
    display as error "FAIL: one usable coefficient draw"
}
capture erase "`file'"

**# A zero observed ratio and an all-zero set of draws are defined
local ++tests
local file "`outdir'/zero-rr.svg"
capture noisily {
    clear
    set obs 10
    generate double corrected_rr = 0
    tempfile draws
    save "`draws'"
    qba_plot, distribution using("`draws'") observed(0) saving("`file'")
    assert "`r(measure)'" == "RR"
    _qba_qa_assert_file_contains using "`file'", pattern("Probability mass")
    capture qba_plot, distribution using("`draws'") observed(0) null(0)
    assert _rc == 198
}
if _rc {
    local ++fail
    display as error "FAIL: a defined zero RR distribution"
}
capture erase "`file'"

**# The null threshold can differ from one by one representable step
local ++tests
capture noisily {
    clear
    qba_plot, tipping a(3) b(3) c(5) d(5) steps(2) ///
        param1(p1) range1(0 .1) param2(p0) range2(.8 1) ///
        base_rrcd(2) null(1.0000000000000002)
    assert r(n_missing) == 0
    serset set 0
    serset use, clear
    assert _N == 4
    assert inlist(x, 0, .1) & inlist(y, .8, 1)
}
if _rc {
    local ++fail
    display as error "FAIL: adjacent null value changed tipping classification"
}

**# Equality on either side of the tipping comparison is not a crossing
foreach observed in .5 1 2 {
    local ++tests
    capture noisily {
        clear
        local p1 = `observed' >= 1
        local p0 = 1 - `p1'
        qba_plot, tipping a(`observed') b(1) c(1) d(1) steps(2) ///
            param1(p1) range1(`p1' `p1') param2(p0) range2(`p0' `p0') base_rrcd(2)
        assert r(n_missing) == 0
        serset set 0
        serset use, clear
        assert _N == 0
        serset set 1
        serset use, clear
        assert _N == 4 & x == `p1' & y == `p0'
    }
    if _rc {
        local ++fail
        display as error "FAIL: an observed or corrected value of one counted as a crossing"
    }
}

**# A near-singular but identifiable pair produces balanced corrected cells
foreach route in tornado tipping {
    local ++tests
    capture noisily {
        clear
        local cells "a(1) b(1.0000000000000002) c(1) d(1.0000000000000002)"
        local sweep "base_se(.5)"
        if "`route'" == "tipping" local sweep "param2(se) range2(.5 .5)"
        qba_plot, `route' `cells' steps(2) param1(sp) ///
            range1(.5000000000000001 .5000000000000001) `sweep'
        assert r(n_missing) == 0
        if "`route'" == "tornado" {
            serset use, clear
            assert _N == 2 & corrected == 1
        }
    }
    if _rc {
        local ++fail
        display as error "FAIL: identifiable near-singular `route' grid"
    }
}

rmdir "`outdir'"
_qba_qa_restore_isolation, origplus("`orig_plus'") ///
    origpersonal("`orig_personal'") plusdir("`plusdir'") ///
    personaldir("`personaldir'") uninstall
local pass = `tests' - `fail'
display "RESULT: test_qba_plot_review tests=`tests' pass=`pass' fail=`fail'"
if `fail' exit 1
