* run_all.do -- curated qba QA lanes
* Usage: cd qba/qa && stata-mp -b do run_all.do [quick|core|full|crossval]

version 16.0

args mode extra
local mode = lower(strtrim("`mode'"))
if "`mode'" == "" local mode "full"
if "`extra'" != "" {
    display as error "run_all.do accepts one lane argument"
    exit 198
}

local quick_suites test_qba test_qba_v110 test_qba_v111 test_qba_v112 ///
    test_qba_v113 test_qba_v120 test_qba_v123 ///
    test_qba_review_regressions ///
    test_qba_multi_review test_qba_plot_review test_qba_tables_review ///
    test_qba_confound_review test_qba_sessions ///
    test_qba_errors ///
    test_qba_fml2023 ///
    test_qba_contract_detect ///
    test_qba_qa_common_bootstrap test_qba_qa_assert_helpers ///
    test_qba_qa_text_assertions test_qba_qa_manifest_sync ///
    test_refactor_distribution_loader_install ///
    test_refactor_distribution_autoload ///
    test_refactor_distribution_parser_contracts ///
    test_refactor_mc_return_contracts test_refactor_mc_known_answer ///
    test_refactor_rng_contracts ///
    test_refactor_saving_parser_adversarial ///
    test_refactor_save_failure_contracts test_refactor_saved_schema ///
    test_refactor_qba_plot_cell_contracts test_refactor_qba_plot_contracts

local validation_suites validation_qba_metamorphic validation_qba_precision validation_qba validation_qba_boundaries ///
    validation_qba_fixture_contract validation_qba_fixture_plots test_qba_plot_fixture_state validation_qba_fixture_routes validation_qba_fixture_domains validation_qba_fixture_callers validation_qba_fixture_ci_domain test_qba_plot_fixture_files ///
    validation_qba_known_misclass validation_qba_known_selection ///
    validation_qba_known_confound validation_qba_known_multi ///
    validation_qba_known_plot

local adversarial_suites test_qba_adversarial_misclass ///
    test_qba_hostile ///
    test_qba_adversarial_misclass_deep ///
    test_qba_adversarial_selection_confound test_qba_adversarial_selection_deep ///
    test_qba_adversarial_confound_deep ///
    test_qba_adversarial_multi_plot test_qba_adversarial_multi_deep

local release_suites test_qba_docs test_qba_documentation_examples test_qba_plot_release_deep
local crossval_suites crossval_python_qba crossval_external_qba ///
    crossval_fml_totalerror crossval_episensr_dta ///
    crossval_qba_published_greenland-1996 crossval_qba_published_fox-maclehose-lash-2023
local core_suites `quick_suites' `validation_suites' ///
    `adversarial_suites' `release_suites'

* Balance the two private workers. Render the documentation examples
* alongside the published reproductions to keep both processors busy.
local examples test_qba_documentation_examples
local parallel_main : list core_suites - examples
local parallel_reference `crossval_suites' `examples'

* Let the standalone manifest check inspect the actual expanded lists.
* This internal query must not clear the calling suite or open a sandbox.
if "`mode'" == "_inventory" {
    c_local parallel_main "`parallel_main'"
    c_local parallel_reference "`parallel_reference'"
    c_local inventory "`core_suites' `crossval_suites'"
    exit
}
if !inlist("`mode'", "quick", "core", "full", "crossval", "_main", "_reference") {
    display as error "unknown lane `mode'; choose quick, core, full, or crossval"
    exit 198
}

clear all
quietly do "_qba_qa_common.do"

local qa_dir "`c(pwd)'"
_qba_qa_isolate
local _orig_plus `"`r(orig_plus)'"'
local _orig_personal `"`r(orig_personal)'"'
local _qba_plus `"`r(plusdir)'"'
local _qba_personal `"`r(personaldir)'"'

if "`mode'" == "quick" local suites `quick_suites'
else if "`mode'" == "core" local suites `core_suites'
else if "`mode'" == "crossval" local suites `crossval_suites'
else if "`mode'" == "_main" local suites `parallel_main'
else if "`mode'" == "_reference" local suites `parallel_reference'
else local suites `core_suites' `crossval_suites'

local pass = 0
local fail = 0
local skip = 0

* Each suite can clear programs or prepend its source tree to adopath.
* Keep later install tests on the original search path and read only this
* invocation's output. Long suite names must fit on one RESULT line.
local saved_ado : copy global S_ADO
local saved_linesize = c(linesize)
capture log close _all
tempfile report
foreach f of local suites {
    set linesize 255
    quietly log using "`report'", replace text name(_qba_lane)
    capture noisily do "`qa_dir'/`f'.do" _qba_lane
    local rc = _rc
    capture quietly log close _qba_lane
    local log_rc = _rc
    if `rc' capture log close _all
    global S_ADO : copy local saved_ado
    quietly cd "`qa_dir'"
    sysdir set PLUS "`_qba_plus'"
    sysdir set PERSONAL "`_qba_personal'"
    capture confirm file "`_qba_plus'/q/qba.ado"
    if !_rc capture ado uninstall qba
    if !`rc' {
        quietly do "_qba_qa_common.do"
        capture _qba_qa_check_result using "`report'", suite("`f'")
        if _rc | `log_rc' {
            display as error "`f'.do did not report one fully passed RESULT"
            local rc = 9
        }
    }
    if `rc' == 77 {
        local ++skip
        display as text "SKIPPED: `f'.do (optional dependency)"
    }
    else if `rc' {
        local ++fail
        display as error "FAILED: `f'.do (error `rc')"
    }
    else {
        local ++pass
        display as result "PASSED: `f'.do"
    }
}

set linesize `saved_linesize'
capture sysdir set PLUS "`_orig_plus'"
capture sysdir set PERSONAL "`_orig_personal'"
net set ado PLUS
capture shell rm -rf "`_qba_plus'" "`_qba_personal'"

display as text ""
display as result "=== `mode' QA Summary: `pass' passed, `fail' failed, `skip' skipped ==="
local tests = `pass' + `fail' + `skip'
local skip_is_failure = (`skip' > 0 & inlist("`mode'", "full", "crossval", "_main", "_reference"))
if `fail' > 0 | `skip_is_failure' {
    display "RESULT: run_all tests=`tests' pass=`pass' fail=`fail' skip=`skip'"
    exit 1
}
display "RESULT: run_all tests=`tests' pass=`pass' fail=`fail' skip=`skip'"
