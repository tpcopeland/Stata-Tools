*! test_qba_sessions.do -- model restoration, failed calls, saved names and graph data
*! Author: Timothy P Copeland, Karolinska Institutet
version 16.0
clear all
do _qba_qa_common.do
_qba_qa_root
adopath ++ "`r(pkg_dir)'"
do _qa_state.do
do _qa_lifecycle.do
do _qa_parity.do
do _qa_hostile.do

local tests 0
local fail 0
local table "a(30) b(30) c(20) d(40)"
local sel "sela(.5) selb(1) selc(1) seld(1)"
sysuse auto, clear
quietly regress price mpg weight
matrix _wa = (1, 2)
scalar _bf = 123

**# Catalogue success and failure preserve user objects and estimates
local ++tests
capture noisily {
    qa_state_snapshot, tag(catalog)
    qba, version
    assert regexm("`r(version)'", "^[0-9]+[.][0-9]+[.][0-9]+$")
    qa_state_compare, tag(catalog)
    qa_state_snapshot, tag(badcatalog)
    capture qba, unsupported
    assert _rc == 198
    qa_state_compare, tag(badcatalog)
}
if _rc {
    local ++fail
    display as error "FAIL: catalogue state"
}

**# Rejection after draws must not reseed or advance the caller's RNG
foreach cmd in misclass selection multi confound {
    local ++tests
    capture noisily {
        set seed 2293
        qa_state_snapshot, tag(bad`cmd') predict(xb)
        if "`cmd'" == "misclass" {
            capture qba_misclass, `table' seca(.9) spca(.9) dist_se(uniform 2 3) reps(100) seed(47)
            assert _rc == 198
        }
        if "`cmd'" == "selection" {
            capture qba_selection, `table' `sel' dist_sela(uniform 2 3) reps(100) seed(47)
            assert _rc == 198
        }
        if "`cmd'" == "multi" {
            capture qba_multi, `table' `sel' dist_sela(uniform 2 3) reps(100) seed(47)
            assert _rc == 198
        }
        if "`cmd'" == "confound" {
            capture qba_confound, estimate(2) p1(.8) p0(.2) rrcd(2) dist_p1(uniform 2 3) reps(100) seed(47)
            assert _rc == 198
        }
        qa_state_compare, tag(bad`cmd')
    }
    if _rc {
        local ++fail
        display as error "FAIL: rejected `cmd' simulation changed caller state"
    }
}

**# Restoration after a fit on different rows with different predictors
local ++tests
capture noisily {
    tempfile mis selection multi conf
    local fitA "regress price mpg weight"
    local fitB "regress price mpg foreign if weight < 4000"
    local sim "reps(100) seed(319)"
    qa_lifecycle, fita(`fitA') fitb(`fitB') post( ///
        qba_confound, from_model coef(mpg) p1(.5) p0(0) confeffect(2) `sim' saving(`conf', replace); ///
        qba_misclass, `table' seca(1) spca(1) `sim' saving(`mis', replace); ///
        qba_selection, `table' `sel' `sim' saving(`selection', replace); ///
        qba_multi, `table' `sel' p1(1) p0(0) rrcd(4) `sim' saving(`multi', replace); ///
        qba_plot, tornado `table' param1(sela) range1(.5 1) steps(3) name(_qlife) replace)
    * Check the curve retained by the restored fit, without drawing it again.
    quietly serset
    local series = r(id)
    quietly qba_selection, `table' sela(.75) selb(1) selc(1) seld(1)
    qa_surface_parity, expect(8/3) result(r(corrected)) serset(`series' corrected 2)
    tempname expected
    scalar `expected' = _b[mpg] - 1
    foreach dataset in mis selection multi conf {
        preserve
        use "``dataset''", clear
        assert _N == 100
        if "`dataset'" == "mis" assert corrected_or == 2
        if "`dataset'" == "selection" assert corrected_or == 4
        if "`dataset'" == "multi" assert corrected_or == 1
        if "`dataset'" == "conf" assert corrected_coefficient == scalar(`expected')
        restore
    }
}
local rc = _rc
capture restore
capture graph drop _qlife
if `rc' {
    local ++fail
    display as error "FAIL: restored model and regenerated files, rc=`rc'"
}

**# Saved HR and IRR draws must be readable by the distribution plot.
foreach effect in HR IRR {
    local ++tests
    capture noisily {
        tempfile draws svg
        local path "`svg'.svg"
        quietly qba_confound, estimate(2) measure(`effect') p1(.6) p0(.2) ///
            rrcd(2) dist_p1(uniform .55 .65) reps(100) seed(816) saving("`draws'", replace)
        assert r(n_valid) == 100 & "`r(measure)'" == "`effect'"
        preserve
        use "`draws'", clear
        local var corrected_`=lower("`effect'")'
        assert _N == 100 & abs(`var' - 2*1.2/(1+p1)) < 1e-12
        restore
        local choose ""
        if "`effect'" == "IRR" local choose "measure(irr)"
        qba_plot, distribution using("`draws'") observed(2) `choose' ///
            name(_qdplots) saving("`path'")
        assert "`r(measure)'" == "`effect'" & "`r(plot_type)'" == "distribution"
        assert strpos(fileread("`path'"), "Corrected `effect'") > 0
        capture qba_plot, tornado `table' param1(sela) range1(.5 1) measure(`effect')
        assert _rc == 198
    }
    local rc = _rc
    capture restore
    capture graph drop _qdplots
    capture erase "`path'"
    if `rc' {
        local ++fail
        display as error "FAIL: saved `effect' distribution graph"
    }
}

**# Valid ratio inputs below the normal range must survive numeric transport
foreach cmd in misclass selection confound {
    local ++tests
    capture noisily {
        local tiny "a(1e-309) b(1e-309) c(1) d(1)"
        local misclass "`tiny' seca(1) spca(1)"
        local selection "`tiny' sela(1) selb(1) selc(1) seld(1)"
        local confound "estimate(1e-309) p1(0) p0(0) rrcd(2)"
        foreach n in 0 100 {
            qba_`cmd', ``cmd'' reps(`n')
            if "`cmd'" == "confound" assert r(corrected) == 1e-309
            else assert abs(r(corrected) - 1) < 1e-12
        }
    }
    if _rc {
        local ++fail
        display as error "FAIL: `cmd' subnormal inputs"
    }
}

**# Preserve a positive subnormal result through table inversion and summary
foreach cmd in misclass selection multi {
    local ++tests
    capture noisily {
        local options "sela(1) selb(1) selc(1) seld(1)"
        if "`cmd'" == "misclass" local options "seca(1) spca(1)"
        foreach m in OR RR {
            tempname expected
            scalar `expected' = cond("`m'" == "OR", 1e-309, 2e-309)
            qba_`cmd', a(1e-309) b(1) c(1) d(1) `options' measure(`m') reps(100)
            assert r(n_valid) == 100
            assert abs(r(observed)/`expected' - 1) < 1e-12
            assert abs(r(corrected)/`expected' - 1) < 1e-12
        }
    }
    if _rc {
        local ++fail
        display as error "FAIL: `cmd' subnormal identity result"
    }
}

**# The intermediate confounding factor can overflow while the result is finite
local ++tests
capture noisily {
    tempfile corrected
    qba_confound, estimate(1e200) measure(RR) p1(0) p0(1) rrcd(1e-309) reps(100) ///
        saving("`corrected'", replace)
    assert r(n_valid) == 100 & abs(r(corrected)/1e-109 - 1) < 1e-12
    preserve
    use "`corrected'", clear
    assert _N == 100 & missing(bias_factor) & abs(corrected_rr/1e-109 - 1) < 1e-12
}
local rc = _rc
capture restore
if `rc' {
    local ++fail
    display as error "FAIL: representable simulated confounding result"
}

**# The same finite correction must survive in the tornado grid.
local ++tests
capture noisily {
    preserve
    clear
    set obs 2
    generate double x = _n-1
    generate double z = .
    _qba_plot_grid z, family(confound) type(exposure) measure(OR) ///
        a(1e200) b(1) c(1) d(1) observed(1e200) param1(p1) x(x) ///
        se(.9) sp(.9) p1(0) p0(1) rrcd(1e-309)
    assert abs(z[1]/1e-109 - 1) < 1e-12 & z[2] == 1e200
}
local rc = _rc
capture restore
if `rc' {
    local ++fail
    display as error "FAIL: representable confounding grid"
}

**# Commas, Unicode, and literal macro text in user-supplied names
qa_hostile_strings
local names "`r(names)'"
foreach cmd in misclass selection multi confound {
    local ++tests
    capture noisily {
        tempfile stub
        mata: st_local("path",st_local("stub")+st_global("QA_HS_COMMA")+st_global("QA_HS_UNICODE")+st_global("QA_HS_DOLLAR")+".dta")
        local misclass "`table' seca(1) spca(1)"
        local selection "`table' `sel'"
        local multi "`table' `sel' p1(1) p0(0) rrcd(4)"
        local confound "estimate(2) p1(1) p0(0) rrcd(4)"
        quietly qba_`cmd', ``cmd'' reps(100) saving(`"`macval(path)'"', replace)
        assert r(n_valid) == 100
        mata: assert(fileexists(st_local("path")))
        mata: unlink(st_local("path"))
    }
    if _rc {
        local ++fail
        display as error "FAIL: literal `cmd' file path"
    }
}
foreach g in `names' QA_HS_GLB {
    macro drop `g'
}
display "RESULT: test_qba_sessions tests=`tests' pass=`=`tests'-`fail'' fail=`fail'"
if `fail' exit 1
