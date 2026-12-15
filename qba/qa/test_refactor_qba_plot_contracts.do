* test_refactor_qba_plot_contracts.do -- branch helper public returns
* Package: qba

clear all
version 16.0

capture do "_qba_qa_common.do"
if _rc {
    do "qa/_qba_qa_common.do"
}

_qba_qa_bootstrap, isolated
local orig_plus `"`r(orig_plus)'"'
local orig_personal `"`r(orig_personal)'"'
local plusdir `"`r(plusdir)'"'
local personaldir `"`r(personaldir)'"'

* One fresh installation and one saved simulation serve all three branches.
local tests 0
local fail 0
local table "a(80) b(120) c(200) d(600)"
local sweep "param1(se) range1(.7 .95)"
local second "param2(sp) range2(.8 .99)"
tempfile mc svg
local existing "`svg'.svg"
foreach check in installed tornado distribution tipping export parser {
    local ++tests
    capture noisily {
        if "`check'" == "installed" {
            discard
            foreach f in _qba_plot_validate_cells _qba_plot_tornado ///
                _qba_plot_distribution _qba_plot_tipping _qba_plot_grid _qba_invert_pair {
                findfile `f'.ado
                confirm file "`r(fn)'"
            }
            qba_misclass, `table' seca(.85) spca(.95) reps(100) seed(51) ///
                dist_se("constant .85") dist_sp("constant .95") saving("`mc'", replace)
            assert r(n_valid) == 100
        }
        if inlist("`check'", "tornado", "tipping", "distribution") {
            if "`check'" == "distribution" {
                qba_plot, distribution using("`mc'") observed(2) ///
                    name(qba_refactor_parser, replace) title("Parser, comma title") ///
                    note("note with comma, preserved")
            }
            else {
                qba_plot, `check' `table' `sweep' `second'
            }
            assert "`r(plot_type)'" == "`check'" & "`r(measure)'" == "OR"
            assert "`r(scheme)'" != ""
            if "`check'" == "distribution" {
                capture confirm scalar r(n_missing)
                assert _rc != 0
                graph drop qba_refactor_parser
            }
            else assert !missing(r(n_missing)) & r(n_missing) >= 0
        }
        if "`check'" == "export" {
            qba_plot, tornado `table' `sweep' saving("`existing'") replace
            assert "`r(plot_type)'" == "tornado"
            confirm file "`existing'"
            capture qba_plot, tornado `table' `sweep' saving("`existing'")
            assert _rc == 602
            assert "`r(plot_type)'" == "tornado" & "`r(measure)'" == "OR"
            assert !missing(r(n_missing)) & r(n_missing) >= 0
        }
        if "`check'" == "parser" {
            capture qba_plot, tornado `table' `sweep' param2(seca) range2(.75 .9)
            assert _rc == 198
            capture qba_plot, tipping `table' `sweep' param2(sela) range2(.7 .95)
            assert _rc == 198
            confirm file "`mc'"
        }
    }
    if _rc {
        local ++fail
        display as error "FAIL: plot `check'"
    }
}
capture erase "`existing'"

_qba_qa_restore_isolation, origplus("`orig_plus'") ///
    origpersonal("`orig_personal'") plusdir("`plusdir'") ///
    personaldir("`personaldir'") uninstall

display "RESULT: test_refactor_qba_plot_contracts tests=`tests' pass=`=`tests'-`fail'' fail=`fail'"
if `fail' exit 1
