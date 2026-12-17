*! run_all.do — canonical QA runner for eplot
*! Usage: cd eplot/qa && stata-mp -b do run_all.do [quick|core|full]

version 16.0
set more off
set varabbrev off

args mode extra

local qa_dir "`c(pwd)'"
do "`qa_dir'/_eplot_qa_common.do"
quietly _eplot_qa_bootstrap
local pass = 0
local fail = 0

local mode = lower(trim("`mode'"))
if "`mode'" == "" local mode "full"

if "`extra'" != "" {
    display as error "run_all.do accepts at most one mode argument."
    exit 198
}

if !inlist("`mode'", "quick", "core", "full") {
    display as error "Unknown QA mode: `mode'"
    display as error "Supported modes: quick, core, full"
    exit 198
}

* _eplot_qa_bootstrap owns isolated sysdir setup and the local package install.
* Each suite reinstalls eplot from the package dir itself; that is intentional
* and harmless under the sandboxed PLUS/PERSONAL.

* Routine development lane: fast functional coverage across the four input modes.
local quick_suites test_eplot_runner test_eplot test_options test_edge_cases test_eplot_errors

* Release smoke lane: quick plus the per-feature regression suites and frame mode.
local core_suites `quick_suites' ///
    test_eplot_frame test_graph_options test_layout ///
    test_colors_routing test_axis_coeflabels test_stars_matrix ///
    test_selection_labels ///
    test_regressions test_eplot_v128 test_eplot_v129 test_eplot_v140 ///
    test_eplot_v142 test_eplot_v150 test_eplot_v151 test_eplot_v160 test_eplot_v161 ///
    test_eplot_v162 test_eplot_v170 test_eplot_v171 test_eplot_v172 test_eplot_vsep test_eplot_varcomp test_eplot_margins test_eplot_quiet test_adversarial ///
    test_eplot_review_2026_10_20 ///
    test_eplot_data_review test_eplot_estimates_review ///
    test_eplot_matrix_review test_eplot_graph_review test_eplot_open_limits

* Canonical release QA: core plus known-answer validation.
local full_suites `core_suites' validation_eplot_precision validation_eplot test_examples validation_eplot_fixture_contract test_help_examples

local suite_list ``mode'_suites'

display as text "eplot QA mode: `mode'"
local total_cases 0
foreach f in `suite_list' {
    clear all
    set more off
    set varabbrev off
    * Refuse a stale sentinel even if it cannot be erased.
    local sentinel "`qa_dir'/.eplot_qa_sentinel_`f'.txt"
    capture erase "`sentinel'"
    confirm new file "`sentinel'"
    capture noisily do "`qa_dir'/`f'.do"
    local _suite_rc = _rc

    * The suite can clear all programs. Reload the reader before checking
    * its evidence independently of the suite's return code.
    quietly do "`qa_dir'/_eplot_qa_common.do"
    capture noisily _eplot_qa_read_result using "`sentinel'", suite(`f') mode(`mode')
    local _sent_rc = _rc
    local _sent_cases = r(cases)

    if `_suite_rc' {
        local ++fail
        display as error "FAILED: `f'.do (rc=`_suite_rc')"
    }
    else if `_sent_rc' {
        local ++fail
        display as error "FAILED: `f'.do (rc=0 but RESULT check failed with rc=`_sent_rc')"
    }
    else {
        local ++pass
        local total_cases = `total_cases' + `_sent_cases'
        display as result "PASSED: `f'.do (`_sent_cases' cases)"
    }
}

display _n as result "=== eplot QA Summary (`mode'): `pass' passed, `fail' failed, `total_cases' cases ==="
display as text "eplot QA lane: `mode'"
* Canonical runner contract, in the exact shape the devkit CLI parses. The
* mode belongs on its own line above: an interposed `mode=' token made this
* line unmatchable, so the CLI fell back to whichever child suite it happened
* to read last.
display "RESULT: run_all tests=`=`pass'+`fail'' pass=`pass' fail=`fail' skip=0"
if `fail' > 0 exit 1
